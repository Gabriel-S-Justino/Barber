import io

from django.core.management import call_command
from django.db import connection
from django.test import Client, TestCase
from django.utils import timezone

from core.auth import issue_token
from core.models import (
    AccessToken,
    LoginWindow,
    PlatformAuditEvent,
    Service,
    Tenant,
    User,
)
from core.platform_auth import issue_platform_session
from core.platform_services import set_user_active
from core.tenancy import activate, tenant_scope

from .base import PASSWORD, fixtures


class AdminPanelTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )
        cls.a = cls.p.tenant
        cls.b = Tenant.objects.create(slug="admin-second", name="Another shop")
        with tenant_scope(cls.b):
            cls.sb = Service.objects.create(name="Hidden service", duration_minutes=30, price=20)
        cls.super = User.objects.create_superuser("admin-console@example.com", PASSWORD)
        activate(cls.a)

    def login(self, user=None):
        self.assertTrue(self.client.login(email=(user or self.super).email, password=PASSWORD))

    def select(self, tenant):
        return self.client.post(
            "/admin/select-tenant/",
            {"tenant": str(tenant.pk), "reason": "Verificar solicitação da unidade"},
        )

    def test_only_superadmin_can_use_console(self):
        for user in [self.admin, self.first]:
            self.login(user)
            self.assertEqual(self.client.get("/admin/").status_code, 302)
            self.client.logout()
        self.login()
        self.assertEqual(self.client.get("/admin/").status_code, 200)

    def test_staff_without_superuser_cannot_log_in_to_console(self):
        self.admin.is_staff = True
        self.admin.save(update_fields=["is_staff"])
        response = self.client.post(
            "/admin/login/", {"username": self.admin.email, "password": PASSWORD, "next": "/admin/"}
        )
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.wsgi_request.user.is_authenticated)

    def test_no_selection_and_expired_selection_show_no_tenant_rows(self):
        self.login()
        response = self.client.get("/admin/core/service/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.context["cl"].result_count, 0)
        session = self.client.session
        session["admin_tenant"] = str(self.a.pk)
        session["admin_tenant_expires"] = timezone.now().timestamp() - 1
        session.save()
        self.assertEqual(self.client.get("/admin/core/service/").context["cl"].result_count, 0)

    def test_tenant_selection_is_audited_and_scoped(self):
        self.login()
        self.assertEqual(self.select(self.a).status_code, 302)
        response = self.client.get("/admin/core/service/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            list(response.context["cl"].result_list.values_list("pk", flat=True)), [self.service.pk]
        )
        self.assertEqual(
            self.client.get(f"/admin/core/service/{self.sb.pk}/change/").status_code, 302
        )
        self.assertTrue(
            PlatformAuditEvent.objects.filter(
                action="admin.tenant_selected", actor=self.super, tenant=self.a
            ).exists()
        )
        self.select(self.b)
        self.assertEqual(
            list(
                self.client.get("/admin/core/service/")
                .context["cl"]
                .result_list.values_list("pk", flat=True)
            ),
            [self.sb.pk],
        )

    def test_business_data_cannot_be_changed_from_admin(self):
        self.login()
        self.select(self.a)
        self.assertEqual(
            self.client.post(
                f"/admin/core/service/{self.service.pk}/change/", {"name": "Bypass"}
            ).status_code,
            403,
        )
        self.assertEqual(self.client.get("/admin/core/service/add/").status_code, 403)
        self.service.refresh_from_db()
        self.assertEqual(self.service.name, "Corte")

    def test_admin_cookie_does_not_authenticate_json_api(self):
        self.login()
        self.assertEqual(self.client.get("/api/v1/platform/tenants/").status_code, 401)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)

    def test_admin_login_is_csrf_protected_and_rate_limited(self):
        secure = Client(enforce_csrf_checks=True)
        self.assertEqual(
            secure.post(
                "/admin/login/", {"username": self.super.email, "password": PASSWORD}
            ).status_code,
            403,
        )
        for _ in range(11):
            self.client.post("/admin/login/", {"username": self.super.email, "password": "wrong"})
        response = self.client.post(
            "/admin/login/", {"username": self.super.email, "password": PASSWORD}
        )
        self.assertContains(response, "Muitas tentativas")
        self.assertTrue(LoginWindow.objects.exists())

    def test_disabled_then_reenabled_user_cannot_reuse_admin_cookie(self):
        self.login()
        other = User.objects.create_superuser("other-console@example.com", PASSWORD)
        version = self.super.auth_version
        set_user_active(other, self.super.pk, False)
        set_user_active(other, self.super.pk, True)
        self.super.refresh_from_db()
        self.assertGreater(self.super.auth_version, version)
        self.assertEqual(self.client.get("/admin/").status_code, 302)

    def test_privilege_removal_and_regrant_invalidates_old_api_and_cookie_credentials(self):
        self.login()
        raw, _ = issue_platform_session(self.super)
        self.super.is_staff = False
        self.super.save(update_fields=["is_staff"])
        self.super.is_staff = True
        self.super.save(update_fields=["is_staff"])
        self.assertEqual(self.client.get("/admin/").status_code, 302)
        self.assertEqual(
            self.client.get(
                "/api/v1/platform/auth/me/", HTTP_AUTHORIZATION="Bearer " + raw
            ).status_code,
            401,
        )

    def test_user_admin_cannot_change_roles_or_deactivate_self(self):
        self.login()
        response = self.client.post(
            f"/admin/core/user/{self.super.pk}/change/", {"is_active": "", "_save": "Salvar"}
        )
        self.assertEqual(response.status_code, 200)
        self.super.refresh_from_db()
        self.assertTrue(self.super.is_active)
        self.client.post(
            f"/admin/core/user/{self.admin.pk}/change/",
            {"is_active": "on", "is_superuser": "on", "is_staff": "on", "_save": "Salvar"},
        )
        self.admin.refresh_from_db()
        self.assertFalse(self.admin.is_superuser)
        self.assertEqual(self.client.get("/admin/core/user/add/").status_code, 403)

    def test_global_console_actions_revoke_api_sessions(self):
        self.login()
        raw, _ = issue_token(self.admin)
        response = self.client.post(
            f"/admin/core/tenant/{self.a.pk}/change/",
            {"name": self.a.name, "time_zone": self.a.time_zone, "_save": "Salvar"},
        )
        self.assertEqual(response.status_code, 302)
        self.a.refresh_from_db()
        self.assertFalse(self.a.active)
        self.assertFalse(AccessToken.objects.filter(user=self.admin).exists())
        self.assertTrue(
            PlatformAuditEvent.objects.filter(action="tenant.suspended", actor=self.super).exists()
        )

    def test_console_read_uses_rls_under_runtime_role(self):
        self.login()
        self.select(self.a)
        with connection.cursor() as cursor:
            cursor.execute(
                "CREATE ROLE barber_console_runtime NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE"
            )
        call_command("grant_runtime", role="barber_console_runtime", stdout=io.StringIO())
        with connection.cursor() as cursor:
            cursor.execute("SET LOCAL ROLE barber_console_runtime")
        try:
            response = self.client.get("/admin/core/service/")
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.context["cl"].result_count, 1)
        finally:
            with connection.cursor() as cursor:
                cursor.execute("RESET ROLE")
