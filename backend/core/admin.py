"""Superadmin-only operations console; scoped business data is intentionally read-only."""

from datetime import timedelta

from django import forms
from django.contrib import admin
from django.contrib.admin.forms import AdminAuthenticationForm
from django.contrib.auth import get_user_model
from django.core.exceptions import ValidationError
from django.db import transaction
from django.shortcuts import redirect
from django.template.response import TemplateResponse
from django.urls import path, reverse
from django.utils import timezone

from .auth import allow_login
from .models import (
    AccessToken,
    AuditEvent,
    CalendarEntry,
    Customer,
    Membership,
    PlatformAuditEvent,
    PlatformSession,
    Professional,
    Service,
    Tenant,
    WorkingHour,
)
from .platform_auth import platform_authorized
from .platform_services import platform_audit, set_tenant_active, set_user_active
from .tenancy import current_tenant_id, tenant_scope


class SuperadminLoginForm(AdminAuthenticationForm):
    def clean(self):
        email = (self.cleaned_data.get("username") or "").strip().lower()
        self.cleaned_data["username"] = email
        if not allow_login(email, self.request.META.get("REMOTE_ADDR", "unknown")):
            raise ValidationError("Muitas tentativas. Aguarde alguns minutos.")
        return super().clean()

    def confirm_login_allowed(self, user):
        if not platform_authorized(user):
            raise ValidationError("Não foi possível entrar com estas credenciais.")


class TenantSelectionForm(forms.Form):
    tenant = forms.ModelChoiceField(
        queryset=Tenant.objects.filter(active=True).order_by("name"),
        label="Barbearia",
        required=False,
        empty_label="Sem unidade selecionada",
    )
    reason = forms.CharField(
        label="Motivo da consulta", min_length=10, max_length=300, required=False
    )

    def clean(self):
        data = super().clean()
        if data.get("tenant") and len(data.get("reason", "").strip()) < 10:
            self.add_error("reason", "Descreva o motivo em pelo menos 10 caracteres.")
        return data


class BarberAdminSite(admin.AdminSite):
    site_header = "Barber • Administração"
    site_title = "Barber Admin"
    index_title = "Administração da plataforma"
    site_url = "/"
    login_form = SuperadminLoginForm

    def has_permission(self, request):
        return platform_authorized(request.user)

    def each_context(self, request):
        context = super().each_context(request)
        selected = (
            Tenant.objects.filter(pk=current_tenant_id()).first() if current_tenant_id() else None
        )
        context["selected_tenant_name"] = selected.name if selected else None
        return context

    def get_urls(self):
        return [
            path("select-tenant/", self.admin_view(self.select_tenant), name="select_tenant")
        ] + super().get_urls()

    def select_tenant(self, request):
        form = TenantSelectionForm(request.POST or None)
        if request.method == "POST" and form.is_valid():
            tenant = form.cleaned_data["tenant"]
            request.session.pop("admin_tenant", None)
            request.session.pop("admin_tenant_expires", None)
            if tenant:
                request.session["admin_tenant"] = str(tenant.pk)
                request.session["admin_tenant_expires"] = (
                    timezone.now() + timedelta(minutes=15)
                ).timestamp()
                reason = form.cleaned_data["reason"]
                platform_audit(
                    request.user, "admin.tenant_selected", tenant, tenant=tenant, reason=reason
                )
                with tenant_scope(tenant):
                    AuditEvent.objects.create(
                        actor=None,
                        action="platform.access_granted",
                        object_id=str(tenant.pk),
                        changes={
                            "platform_actor_id": request.user.pk,
                            "reason": reason,
                            "source": "django_admin",
                        },
                    )
            return redirect(reverse("admin:index"))
        request.current_app = self.name
        return TemplateResponse(
            request,
            "admin/select_tenant.html",
            {**self.each_context(request), "form": form, "title": "Selecionar barbearia"},
        )

    def login(self, request, extra_context=None):
        response = super().login(request, extra_context)
        if (
            request.method == "POST"
            and response.status_code == 302
            and self.has_permission(request)
        ):
            platform_audit(request.user, "admin.login", request.user)
        return response

    def logout(self, request, extra_context=None):
        actor = (
            get_user_model().objects.get(pk=request.user.pk)
            if self.has_permission(request)
            else None
        )
        response = super().logout(request, extra_context)
        if request.method == "POST" and actor:
            platform_audit(actor, "admin.logout", actor)
        return response

    def password_change(self, request, extra_context=None):
        response = super().password_change(request, extra_context)
        if request.method == "POST" and response.status_code == 302:
            AccessToken.objects.filter(user=request.user).delete()
            PlatformSession.objects.filter(user=request.user).delete()
            platform_audit(request.user, "admin.password_changed", request.user)
        return response


site = BarberAdminSite(name="admin")


class PlatformUserAdmin(admin.ModelAdmin):
    list_display = ["email", "platform_role", "is_active"]
    search_fields = ["email"]
    fields = ["email", "first_name", "last_name", "platform_role", "is_active"]
    readonly_fields = ["email", "first_name", "last_name", "platform_role"]
    actions = None

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    def get_form(self, request, obj=None, **kwargs):
        base = super().get_form(request, obj, **kwargs)

        class SafeForm(base):
            def clean_is_active(self):
                active = self.cleaned_data["is_active"]
                if not active and self.instance.pk == request.user.pk:
                    raise ValidationError("Não é permitido desativar a própria conta.")
                return active

        return SafeForm

    def save_model(self, request, obj, form, change):
        set_user_active(request.user, obj.pk, obj.is_active)


class PlatformTenantAdmin(admin.ModelAdmin):
    list_display = ["name", "slug", "time_zone", "active"]
    search_fields = ["name", "slug"]
    fields = ["slug", "name", "time_zone", "active"]
    readonly_fields = ["slug"]
    actions = None

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    def save_model(self, request, obj, form, change):
        with transaction.atomic():
            tenant = Tenant.objects.select_for_update().get(pk=obj.pk)
            previous_active = tenant.active
            tenant.name, tenant.time_zone = obj.name, obj.time_zone
            tenant.save(update_fields=["name", "time_zone"])
            platform_audit(
                request.user, "tenant.updated", tenant, tenant=tenant, fields=form.changed_data
            )
            if previous_active != obj.active:
                set_tenant_active(request.user, obj.pk, obj.active)


class ReadOnlyAdmin(admin.ModelAdmin):
    actions = None
    list_per_page = 50
    list_max_show_all = 100
    show_full_result_count = False

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    def get_readonly_fields(self, request, obj=None):
        return [field.name for field in self.model._meta.fields] + [
            field.name for field in self.model._meta.many_to_many
        ]


class ScopedReadOnlyAdmin(ReadOnlyAdmin):
    def get_queryset(self, request):
        if current_tenant_id() is None:
            return self.model.unscoped.none()
        return self.model.objects.all()


site.register(get_user_model(), PlatformUserAdmin)
site.register(Tenant, PlatformTenantAdmin)
site.register(
    PlatformAuditEvent,
    type(
        "PlatformAuditAdmin",
        (ReadOnlyAdmin,),
        {"list_display": ["created_at", "actor", "tenant", "action"]},
    ),
)
for model, columns in [
    (Service, ["name", "duration_minutes", "price", "active"]),
    (Professional, ["name", "specialty", "active"]),
    (Customer, ["name", "phone"]),
    (Membership, ["name", "role", "active"]),
    (WorkingHour, ["professional", "weekday", "opens_at", "closes_at"]),
    (CalendarEntry, ["starts_at", "professional", "kind", "status", "service_name"]),
    (AuditEvent, ["created_at", "actor", "action"]),
]:
    site.register(
        model,
        type(model.__name__ + "ReadOnlyAdmin", (ScopedReadOnlyAdmin,), {"list_display": columns}),
    )
