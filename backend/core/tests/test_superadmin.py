import uuid
from datetime import timedelta

from django.test import TransactionTestCase
from django.utils import timezone
from rest_framework.test import APITestCase

from core.auth import digest, issue_token
from core.models import (
    AccessToken,
    AuditEvent,
    CalendarEntry,
    Membership,
    PlatformAuditEvent,
    PlatformSession,
    PlatformTenantAccess,
    Service,
    Tenant,
    User,
)
from core.platform_auth import issue_platform_session
from core.tenancy import activate, platform_delegated, tenant_scope

from .base import PASSWORD, fixtures


class SuperadminTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )
        cls.a = cls.p.tenant
        cls.b = Tenant.objects.create(slug="second-shop", name="Second Shop")
        cls.superadmin = User.objects.create_superuser("superadmin@example.com", PASSWORD)
        with tenant_scope(cls.b):
            cls.other_service = Service.objects.create(
                name="Other", duration_minutes=30, price="60.00"
            )

    def setUp(self):
        activate(self.a)

    def login(self, user=None, password=PASSWORD):
        return self.client.post(
            "/api/v1/platform/auth/login/",
            {"email": (user or self.superadmin).email, "password": password},
            format="json",
        )

    def platform(self):
        result = self.login()
        self.assertEqual(result.status_code, 200, result.data)
        token = result.data["token"]
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + token)
        return token

    def access(self, tenant=None):
        response = self.client.post(
            f"/api/v1/platform/tenants/{(tenant or self.a).pk}/access/",
            {"reason": "Resolver solicitação de suporte"},
            format="json",
        )
        self.assertEqual(response.status_code, 200, response.data)
        return response.data["token"]

    def test_superadmin_login_does_not_require_membership_and_stores_only_digest(self):
        response = self.login()
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["user"]["platform_role"], "superadmin")
        self.assertNotIn("password", response.data["user"])
        raw = response.data["token"]
        self.assertTrue(PlatformSession.objects.filter(digest=digest(raw)).exists())
        self.assertFalse(PlatformSession.objects.filter(digest=raw).exists())
        self.assertFalse(Membership.objects.filter(user=self.superadmin).exists())
        self.assertEqual(response["Cache-Control"], "no-store")

    def test_admin_employee_and_unknown_identity_cannot_log_into_platform(self):
        responses = [
            self.login(self.admin),
            self.login(self.first),
            self.client.post(
                "/api/v1/platform/auth/login/",
                {"email": "unknown@example.com", "password": PASSWORD},
                format="json",
            ),
        ]
        for response in responses:
            self.assertEqual(response.status_code, 401)
        self.assertEqual(responses[0].data, responses[2].data)
        self.assertEqual(PlatformSession.objects.count(), 0)

    def test_staff_alone_is_not_superadmin(self):
        self.admin.is_staff = True
        self.admin.save()
        self.assertEqual(self.login(self.admin).status_code, 401)

    def test_anonymous_and_tenant_token_cannot_access_control_plane(self):
        for route in ["tenants/", "users/", "audit/", "auth/me/", "schema/", ""]:
            self.assertEqual(self.client.get("/api/v1/platform/" + route).status_code, 401)
        raw, _ = issue_token(self.admin)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
        self.assertEqual(self.client.get("/api/v1/platform/tenants/").status_code, 401)
        self.assertEqual(
            self.client.post(
                "/api/v1/platform/tenants/", {"slug": "bad", "name": "Bad"}, format="json"
            ).status_code,
            401,
        )

    def test_platform_session_cannot_read_business_data_until_selecting_tenant(self):
        self.platform()
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)
        self.assertEqual(self.client.get("/api/v1/appointments/").status_code, 401)
        self.assertEqual(self.client.get("/api/v1/platform/").status_code, 200)
        self.assertEqual(self.client.get("/api/v1/platform/tenants/").data["count"], 2)
        self.assertEqual(self.client.get("/api/v1/platform/users/").data["count"], 4)
        self.assertEqual(self.client.get("/api/v1/platform/schema/").status_code, 200)

    def test_tenant_access_is_scoped_and_does_not_create_a_membership(self):
        self.platform()
        raw = self.access()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
        response = self.client.get("/api/v1/services/")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual([item["id"] for item in response.data["results"]], [str(self.service.pk)])
        self.assertEqual(
            self.client.get(f"/api/v1/services/{self.other_service.pk}/").status_code, 404
        )
        self.assertEqual(self.client.get("/api/v1/platform/tenants/").status_code, 401)
        me = self.client.get("/api/v1/auth/me/")
        self.assertEqual(me.data["access_role"], "admin")
        self.assertEqual(me.data["platform_role"], "superadmin")
        self.assertIsNone(me.data["membership"])
        self.assertFalse(Membership.objects.filter(user=self.superadmin).exists())
        self.assertFalse(platform_delegated(self.superadmin))  # Restored after request.

    def test_tenant_mutations_are_audited_in_both_scopes(self):
        self.platform()
        raw = self.access()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
        response = self.client.post(
            "/api/v1/services/",
            {"name": "New Service", "price": "45.00", "duration_minutes": 30},
            format="json",
        )
        self.assertEqual(response.status_code, 201, response.data)
        event = PlatformAuditEvent.objects.get(action="tenant.service.created")
        self.assertEqual(event.actor_id, self.superadmin.pk)
        self.assertEqual(event.tenant_id, self.a.pk)
        local = AuditEvent.objects.get(action="service.created")
        self.assertIsNone(local.actor)
        self.assertEqual(local.changes["platform_actor_id"], self.superadmin.pk)
        self.assertTrue(PlatformAuditEvent.objects.filter(action="tenant.access_granted").exists())
        self.assertTrue(AuditEvent.objects.filter(action="platform.access_granted").exists())

    def test_superadmin_can_book_and_transfer_without_membership(self):
        self.platform()
        raw = self.access()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
        data = {
            "customer_name": "Cliente",
            "customer_phone": self.customer.phone,
            "professional": str(self.p.pk),
            "service": str(self.service.pk),
            "starts_at": self.start.isoformat(),
            "idempotency_key": str(uuid.uuid4()),
        }
        response = self.client.post("/api/v1/appointments/", data, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        entry_id = response.data["id"]
        self.assertIsNone(CalendarEntry.objects.get(pk=entry_id).created_by)
        response = self.client.post(
            f"/api/v1/appointments/{entry_id}/transfer/",
            {"professional": str(self.q.pk)},
            format="json",
        )
        self.assertEqual(response.status_code, 200, response.data)
        self.assertTrue(
            PlatformAuditEvent.objects.filter(
                action="tenant.booking.transferred", actor=self.superadmin
            ).exists()
        )

    def test_same_superadmin_can_be_employee_normally_and_admin_only_with_delegation(self):
        Membership.objects.create(user=self.superadmin, name="Employee", role="employee")
        normal, _ = issue_token(self.superadmin)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + normal)
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 403)
        self.platform()
        support = self.access()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + support)
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 200)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + normal)
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 403)
        self.assertEqual(self.superadmin.membership.role, "employee")

    def test_reason_required_and_suspended_tenant_cannot_be_accessed(self):
        self.platform()
        url = f"/api/v1/platform/tenants/{self.a.pk}/access/"
        self.assertEqual(self.client.post(url, {}, format="json").status_code, 400)
        self.assertEqual(self.client.post(url, {"reason": "small"}, format="json").status_code, 400)
        self.client.post(f"/api/v1/platform/tenants/{self.a.pk}/suspend/")
        self.assertEqual(
            self.client.post(url, {"reason": "Reason for support"}, format="json").status_code, 400
        )

    def test_suspend_revokes_both_kinds_of_tenant_session_and_reactivation_does_not_restore(self):
        tenant_token, _ = issue_token(self.admin)
        platform = self.platform()
        support = self.access()
        response = self.client.post(f"/api/v1/platform/tenants/{self.a.pk}/suspend/")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(AccessToken.objects.filter(tenant=self.a).exists())
        self.assertFalse(PlatformTenantAccess.objects.filter(tenant=self.a).exists())
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + support)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + platform)
        self.assertEqual(
            self.client.post(f"/api/v1/platform/tenants/{self.a.pk}/activate/").status_code, 200
        )
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + tenant_token)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)

    def test_platform_logout_revokes_delegated_access(self):
        platform = self.platform()
        support = self.access()
        self.assertEqual(self.client.post("/api/v1/platform/auth/logout/").status_code, 204)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + platform)
        self.assertEqual(self.client.get("/api/v1/platform/auth/me/").status_code, 401)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + support)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)

    def test_expired_or_demoted_platform_identity_invalidates_both_sessions(self):
        self.platform()
        support = self.access()
        self.superadmin.is_superuser = False
        self.superadmin.save(update_fields=["is_superuser"])
        self.assertEqual(self.client.get("/api/v1/platform/users/").status_code, 401)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + support)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)

    def test_access_expiry_and_single_grant_per_parent_and_tenant(self):
        platform = self.platform()
        old = self.access()
        newest = self.access()
        self.assertEqual(PlatformTenantAccess.objects.count(), 1)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + old)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)
        PlatformTenantAccess.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + newest)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)
        PlatformSession.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + platform)
        self.assertEqual(self.client.get("/api/v1/platform/users/").status_code, 401)

    def test_global_deactivation_revokes_all_access_and_cannot_target_self(self):
        other = User.objects.create_superuser("other-super@example.com", PASSWORD)
        parent, _ = issue_platform_session(other)
        self.platform()
        self.assertEqual(
            self.client.post(f"/api/v1/platform/users/{other.pk}/deactivate/").status_code, 200
        )
        self.assertFalse(PlatformSession.objects.filter(user=other).exists())
        self.assertEqual(
            self.client.post(
                f"/api/v1/platform/users/{self.superadmin.pk}/deactivate/"
            ).status_code,
            400,
        )
        self.assertEqual(
            self.client.post(f"/api/v1/platform/users/{other.pk}/activate/").status_code, 200
        )
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + parent)
        self.assertEqual(self.client.get("/api/v1/platform/auth/me/").status_code, 401)

    def test_user_role_flags_cannot_be_assigned_through_tenant_invitation(self):
        normal, _ = issue_token(self.admin)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + normal)
        for body in [
            dict(email="new@example.com", name="New", role="superadmin"),
            dict(email="new@example.com", name="New", role="admin", is_superuser=True),
        ]:
            self.assertEqual(
                self.client.post("/api/v1/invitations/", body, format="json").status_code, 400
            )

    def test_create_tenant_returns_owner_invitation_without_resetting_identity(self):
        self.platform()
        response = self.client.post(
            "/api/v1/platform/tenants/",
            {
                "slug": "brand-new",
                "name": "Brand New",
                "owner_email": self.admin.email,
                "owner_name": "Owner",
            },
            format="json",
        )
        self.assertEqual(response.status_code, 201, response.data)
        self.assertNotIn("whatsapp_secret_prefix", response.data["tenant"])
        self.client.credentials()
        body = {
            "tenant": "brand-new",
            "email": self.admin.email,
            "password": PASSWORD,
            "invite_token": response.data["invite_token"],
        }
        response = self.client.post("/api/v1/auth/accept-invitation/", body, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["user"]["membership"]["role"], "admin")
        self.admin.refresh_from_db()
        self.assertTrue(self.admin.check_password(PASSWORD))

    def test_tenant_configuration_is_editable_without_allowing_secret_assignment(self):
        self.platform()
        url = f"/api/v1/platform/tenants/{self.b.pk}/"
        self.assertEqual(
            self.client.patch(url, {"name": "Changed"}, format="json").status_code, 200
        )
        self.assertEqual(
            self.client.patch(
                url, {"whatsapp_secret_prefix": "ATTACKER"}, format="json"
            ).status_code,
            400,
        )
        self.assertEqual(self.client.patch(url, {"active": False}, format="json").status_code, 400)

    def test_platform_password_change_revokes_every_session(self):
        self.platform()
        self.access()
        response = self.client.post(
            "/api/v1/platform/auth/password/",
            {"current_password": PASSWORD, "new_password": "NewPlatform!Password42"},
            format="json",
        )
        self.assertEqual(response.status_code, 204)
        self.assertEqual(PlatformSession.objects.count(), 0)
        self.assertEqual(PlatformTenantAccess.objects.count(), 0)
        self.assertEqual(self.client.get("/api/v1/platform/auth/me/").status_code, 401)

    def test_platform_session_count_is_bounded(self):
        for _ in range(5):
            self.assertEqual(self.login().status_code, 200)
        self.assertEqual(PlatformSession.objects.count(), 3)

    def test_normal_admin_cannot_read_global_audit(self):
        self.platform()
        self.assertEqual(self.client.get("/api/v1/platform/audit/").status_code, 200)
        normal, _ = issue_token(self.admin)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + normal)
        self.assertEqual(self.client.get("/api/v1/platform/audit/").status_code, 401)

    def test_platform_delegation_works_under_runtime_role_without_bypassing_rls(self):
        import io

        from django.core.management import call_command
        from django.db import DatabaseError, connection, transaction

        with connection.cursor() as cursor:
            cursor.execute(
                "CREATE ROLE barber_superadmin_runtime NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE"
            )
        call_command("grant_runtime", role="barber_superadmin_runtime", stdout=io.StringIO())
        with connection.cursor() as cursor:
            cursor.execute("SET LOCAL ROLE barber_superadmin_runtime")
        try:
            self.platform()
            support = self.access(self.b)
            self.client.credentials(HTTP_AUTHORIZATION="Bearer " + support)
            response = self.client.get("/api/v1/services/")
            self.assertEqual(response.status_code, 200, response.data)
            self.assertEqual(
                [row["id"] for row in response.data["results"]], [str(self.other_service.pk)]
            )
            self.assertEqual(
                self.client.get(f"/api/v1/services/{self.service.pk}/").status_code, 404
            )
            # Request context has been restored to A on the same SQL connection.
            self.assertEqual(list(Service.unscoped.values_list("pk", flat=True)), [self.service.pk])
            with self.assertRaises(DatabaseError), transaction.atomic():
                PlatformAuditEvent.objects.all().update(changes={})
        finally:
            with connection.cursor() as cursor:
                cursor.execute("RESET ROLE")

    def test_platform_role_cannot_be_mutated_over_http(self):
        self.platform()
        self.assertEqual(
            self.client.patch(
                f"/api/v1/platform/users/{self.admin.pk}/", {"is_superuser": True}, format="json"
            ).status_code,
            405,
        )
        self.admin.refresh_from_db()
        self.assertFalse(self.admin.is_superuser)


class ConcurrentSuperadminTests(TransactionTestCase):
    def test_two_superadmins_cannot_deactivate_each_other_concurrently(self):
        from concurrent.futures import ThreadPoolExecutor
        from threading import Barrier

        from django.db import connections
        from rest_framework.test import APIClient

        first = User.objects.create_superuser("one-super@example.com", PASSWORD)
        second = User.objects.create_superuser("two-super@example.com", PASSWORD)
        one, _ = issue_platform_session(first)
        two, _ = issue_platform_session(second)
        barrier = Barrier(2)

        def disable(args):
            token, target = args
            connections.close_all()
            try:
                client = APIClient()
                client.credentials(HTTP_AUTHORIZATION="Bearer " + token)
                barrier.wait(timeout=10)
                return client.post(f"/api/v1/platform/users/{target}/deactivate/").status_code
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=2) as executor:
            statuses = list(executor.map(disable, [(one, second.pk), (two, first.pk)]))
        self.assertEqual(statuses.count(200), 1, statuses)
        self.assertTrue(all(status in [200, 401, 403] for status in statuses), statuses)
        self.assertEqual(User.objects.filter(is_superuser=True, is_active=True).count(), 1)
