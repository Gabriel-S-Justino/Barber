"""Control plane. Only platform credentials authorize these endpoints."""

import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import authenticate, password_validation
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import mixins, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import (
    AuthenticationFailed,
    PermissionDenied,
    Throttled,
    ValidationError,
)
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from . import platform_serializers as s
from .auth import allow_login, digest
from .models import (
    AccessToken,
    AuditEvent,
    Invitation,
    PlatformAuditEvent,
    PlatformSession,
    PlatformTenantAccess,
    Tenant,
    User,
)
from .platform_auth import (
    PlatformAuthentication,
    SuperadminOnly,
    issue_platform_session,
    platform_authorized,
    session_valid,
)
from .scheduling import advisory_lock
from .serializers import PasswordSerializer
from .tenancy import tenant_scope
from .views import valid


def platform_audit(actor, action, obj, *, tenant=None, **changes):
    PlatformAuditEvent.objects.create(
        actor=actor, tenant=tenant, action=action, object_id=str(obj.pk), changes=changes
    )


class PlatformLoginView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def get_authenticate_header(self, request):
        return "Bearer"

    @extend_schema(request=s.PlatformLoginSerializer, responses=s.PlatformTokenSerializer)
    def post(self, request):
        data = valid(s.PlatformLoginSerializer, request.data)
        email = data["email"].strip().lower()
        if not allow_login(email, request.META.get("REMOTE_ADDR", "unknown")):
            raise Throttled(wait=600)
        user = authenticate(request=request, email=email, password=data["password"])
        if not user or not platform_authorized(user):
            raise AuthenticationFailed("Email ou senha inválidos.")
        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=user.pk)
            if not platform_authorized(user) or not user.check_password(data["password"]):
                raise AuthenticationFailed("Email ou senha inválidos.")
            token, expires = issue_platform_session(user)
            platform_audit(user, "platform.login", user)
        return Response(
            {"token": token, "expires_at": expires, "user": s.PlatformUserSerializer(user).data}
        )


class PlatformView(APIView):
    authentication_classes = [PlatformAuthentication]
    permission_classes = [SuperadminOnly]


class PlatformMeView(PlatformView):
    @extend_schema(responses=s.PlatformUserSerializer)
    def get(self, request):
        return Response(s.PlatformUserSerializer(request.user).data)


class PlatformLogoutView(PlatformView):
    @extend_schema(request=None, responses={204: None})
    def post(self, request):
        with transaction.atomic():
            request.auth.delete()  # Cascades to delegated tenant credentials.
            platform_audit(request.user, "platform.logout", request.user)
        return Response(status=204)


class PlatformPasswordView(PlatformView):
    @extend_schema(request=PasswordSerializer, responses={204: None})
    def post(self, request):
        data = valid(PasswordSerializer, request.data)
        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=request.user.pk)
            if not user.check_password(data["current_password"]):
                raise ValidationError("Senha atual inválida.")
            try:
                password_validation.validate_password(data["new_password"], user)
            except DjangoValidationError as exc:
                raise ValidationError({"new_password": exc.messages}) from None
            user.set_password(data["new_password"])
            user.save(update_fields=["password"])
            AccessToken.objects.filter(user=user).delete()
            PlatformSession.objects.filter(user=user).delete()
            platform_audit(user, "platform.password_changed", user)
        return Response(status=204)


class PlatformViewSet(viewsets.GenericViewSet):
    authentication_classes = [PlatformAuthentication]
    permission_classes = [SuperadminOnly]


class PlatformTenantViewSet(
    mixins.ListModelMixin, mixins.RetrieveModelMixin, mixins.UpdateModelMixin, PlatformViewSet
):
    queryset = Tenant.objects.order_by("slug", "id")
    serializer_class = s.PlatformTenantSerializer
    http_method_names = ["get", "post", "patch", "head", "options"]

    @extend_schema(
        request=s.PlatformTenantCreateSerializer, responses={201: s.PlatformTenantCreatedSerializer}
    )
    def create(self, request):
        data = valid(s.PlatformTenantCreateSerializer, request.data)
        email, name = data.pop("owner_email").strip().lower(), data.pop("owner_name")
        with transaction.atomic():
            tenant = Tenant.objects.create(**data)
            raw = secrets.token_urlsafe(48)
            with tenant_scope(tenant):
                invitation = Invitation.objects.create(
                    email=email,
                    name=name,
                    role="admin",
                    digest=digest(raw),
                    expires_at=timezone.now() + timedelta(hours=24),
                )
            platform_audit(request.user, "tenant.created", tenant, tenant=tenant)
        return Response(
            {
                "tenant": self.get_serializer(tenant).data,
                "invite_token": raw,
                "expires_at": invitation.expires_at,
            },
            status=201,
        )

    def perform_update(self, serializer):
        with transaction.atomic():
            serializer.instance = Tenant.objects.select_for_update().get(pk=serializer.instance.pk)
            tenant = serializer.save()
            platform_audit(
                self.request.user,
                "tenant.updated",
                tenant,
                tenant=tenant,
                fields=list(serializer.validated_data),
            )

    def _set_active(self, active):
        with transaction.atomic():
            tenant = Tenant.objects.select_for_update().get(pk=self.get_object().pk)
            before = tenant.active
            tenant.active = active
            tenant.save(update_fields=["active"])
            if not active:
                AccessToken.objects.filter(tenant=tenant).delete()
                PlatformTenantAccess.objects.filter(tenant=tenant).delete()
            platform_audit(
                self.request.user,
                "tenant.activated" if active else "tenant.suspended",
                tenant,
                tenant=tenant,
                before=before,
                after=active,
            )
        return Response(self.get_serializer(tenant).data)

    @extend_schema(request=None, responses=s.PlatformTenantSerializer)
    @action(detail=True, methods=["post"])
    def suspend(self, request, pk=None):
        return self._set_active(False)

    @extend_schema(request=None, responses=s.PlatformTenantSerializer)
    @action(detail=True, methods=["post"])
    def activate(self, request, pk=None):
        return self._set_active(True)

    @extend_schema(request=s.TenantAccessSerializer, responses=s.TenantAccessResultSerializer)
    @action(detail=True, methods=["post"])
    def access(self, request, pk=None):
        data = valid(s.TenantAccessSerializer, request.data)
        with transaction.atomic():
            session = (
                PlatformSession.objects.select_for_update()
                .select_related("user")
                .filter(pk=request.auth.pk)
                .first()
            )
            if not session or not session_valid(session):
                raise AuthenticationFailed("Sessão inválida ou expirada.")
            tenant = Tenant.objects.select_for_update().get(pk=self.get_object().pk)
            if not tenant.active:
                raise ValidationError("Ative a barbearia antes de acessá-la.")
            expires = min(timezone.now() + settings.PLATFORM_ACCESS_TTL, session.expires_at)
            raw = "support_" + secrets.token_urlsafe(48)
            # Only one delegated session per platform session and tenant.
            PlatformTenantAccess.objects.filter(session=session, tenant=tenant).delete()
            PlatformTenantAccess.objects.create(
                digest=digest(raw), session=session, tenant=tenant, expires_at=expires
            )
            platform_audit(
                request.user, "tenant.access_granted", tenant, tenant=tenant, reason=data["reason"]
            )
            with tenant_scope(tenant):
                AuditEvent.objects.create(
                    actor=None,
                    action="platform.access_granted",
                    object_id=str(tenant.pk),
                    changes={"platform_actor_id": request.user.pk, "reason": data["reason"]},
                )
        return Response(
            {"token": raw, "expires_at": expires, "tenant": self.get_serializer(tenant).data}
        )


class PlatformUserViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, PlatformViewSet):
    queryset = User.objects.order_by("id")
    serializer_class = s.PlatformUserSerializer

    def _set_active(self, active):
        with transaction.atomic():
            advisory_lock("platform-user-administration")
            actor = User.objects.get(pk=self.request.user.pk)
            if not platform_authorized(actor):
                raise PermissionDenied()
            user = User.objects.select_for_update().get(pk=self.get_object().pk)
            if not active and user.pk == actor.pk:
                raise ValidationError("Não é permitido desativar a própria conta de superadmin.")
            before = user.is_active
            user.is_active = active
            user.save(update_fields=["is_active"])
            if not active:
                AccessToken.objects.filter(user=user).delete()
                PlatformSession.objects.filter(user=user).delete()
            platform_audit(
                actor,
                "user.activated" if active else "user.deactivated",
                user,
                before=before,
                after=active,
            )
        return Response(self.get_serializer(user).data)

    @extend_schema(request=None, responses=s.PlatformUserSerializer)
    @action(detail=True, methods=["post"])
    def deactivate(self, request, pk=None):
        return self._set_active(False)

    @extend_schema(request=None, responses=s.PlatformUserSerializer)
    @action(detail=True, methods=["post"])
    def activate(self, request, pk=None):
        return self._set_active(True)


class PlatformAuditViewSet(mixins.ListModelMixin, PlatformViewSet):
    queryset = PlatformAuditEvent.objects.select_related("actor", "tenant").all()
    serializer_class = s.PlatformAuditSerializer
