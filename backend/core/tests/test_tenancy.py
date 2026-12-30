import hashlib
import hmac
import json
import os
import uuid
from contextlib import contextmanager
from datetime import time, timedelta
from unittest.mock import patch

from django.db import DatabaseError, IntegrityError, connection, transaction
from django.test import TestCase
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied
from rest_framework.test import APITestCase

from core.auth import issue_token
from core.models import (
    AccessToken,
    Conversation,
    Customer,
    IncomingMessage,
    Membership,
    Professional,
    Service,
    Tenant,
    WorkingHour,
)
from core.scheduling import create_booking
from core.tenancy import activate, tenant_scope

from .base import PASSWORD, ScopedAPIClient, fixtures


class TenantIsolationTests(APITestCase):
    client_class = ScopedAPIClient

    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )
        cls.a = cls.p.tenant
        cls.b = Tenant.objects.create(
            slug="other",
            name="Outra barbearia",
            time_zone="America/New_York",
            whatsapp_phone_id="987654321",
            whatsapp_secret_prefix="OTHER_META",
        )
        with tenant_scope(cls.b):
            # Same global identity, different permissions and professional association.
            member = Membership.objects.create(
                user=cls.admin, name="Funcionário em B", role="employee"
            )
            Membership.objects.create(user=cls.first, name="Admin em B", role="admin")
            cls.pb = Professional.objects.create(membership=member, name="Profissional B")
            cls.sb = Service.objects.create(name="Serviço B", duration_minutes=30, price="75.00")
            cls.pb.services.add(cls.sb)
            cls.cb = Customer.objects.create(name="Cliente B", phone=cls.customer.phone)
            WorkingHour.objects.bulk_create(
                [
                    WorkingHour(
                        professional=cls.pb, weekday=i, opens_at=time(7), closes_at=time(22)
                    )
                    for i in range(7)
                ]
            )
            cls.eb, _ = create_booking(
                actor=cls.first,
                customer=cls.cb,
                professional=cls.pb,
                service=cls.sb,
                starts_at=cls.start,
                key=uuid.uuid4(),
            )
        activate(cls.a)

    def setUp(self):
        activate(self.a)
        self.client.force_authenticate(self.admin)

    def test_lists_do_not_include_other_tenant_data(self):
        self.assertEqual(self.client.get("/api/v1/services/").data["count"], 1)
        self.assertEqual(self.client.get("/api/v1/customers/").data["count"], 1)
        self.assertEqual(self.client.get("/api/v1/professionals/").data["count"], 2)
        result = self.client.get("/api/v1/appointments/", {"start_date": self.start.date()})
        self.assertEqual(result.data["count"], 0)
        events = self.client.get("/api/v1/audit/").data["results"]
        self.assertNotIn(str(self.eb.pk), [e["object_id"] for e in events])

    def test_cross_tenant_retrieval_and_mutations_are_hidden(self):
        for path in [
            f"services/{self.sb.pk}/",
            f"customers/{self.cb.pk}/",
            f"professionals/{self.pb.pk}/",
            f"appointments/{self.eb.pk}/",
        ]:
            self.assertEqual(self.client.get("/api/v1/" + path).status_code, 404)
        result = self.client.post(
            f"/api/v1/appointments/{self.eb.pk}/status/", {"status": "cancelled"}, format="json"
        )
        self.assertEqual(result.status_code, 404)
        self.assertEqual(
            self.client.patch(
                f"/api/v1/customers/{self.cb.pk}/", {"name": "Hijacked"}, format="json"
            ).status_code,
            404,
        )

    def test_foreign_ids_in_payload_are_rejected(self):
        base = {
            "customer_name": "Cliente",
            "customer_phone": self.customer.phone,
            "professional": str(self.p.pk),
            "service": str(self.service.pk),
            "starts_at": self.start.isoformat(),
            "idempotency_key": str(uuid.uuid4()),
        }
        for changes in [
            {"professional": str(self.pb.pk)},
            {"service": str(self.sb.pk)},
            {"tenant": str(self.b.pk)},
        ]:
            result = self.client.post("/api/v1/appointments/", {**base, **changes}, format="json")
            self.assertEqual(result.status_code, 400, result.data)
        result = self.client.patch(
            f"/api/v1/professionals/{self.p.pk}/", {"services": [str(self.sb.pk)]}, format="json"
        )
        self.assertEqual(result.status_code, 400)

    def test_session_cannot_switch_tenant_using_headers(self):
        result = self.client.get("/api/v1/services/", HTTP_X_TENANT_ID=str(self.b.pk))
        self.assertEqual(result.status_code, 400)
        self.assertEqual(self.client.get("/api/v1/business/").data["id"], str(self.a.pk))

    def test_same_user_has_distinct_roles_per_tenant(self):
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 200)
        with tenant_scope(self.b):
            self.client.force_authenticate(self.admin)
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 403)
        self.assertEqual(self.client.get("/api/v1/professionals/").data["count"], 1)
        self.assertEqual(self.client.get("/api/v1/business/").data["time_zone"], "America/New_York")

    def test_login_selects_membership_and_never_accepts_role(self):
        self.client.force_authenticate(None)
        body = {"tenant": "other", "email": self.admin.email, "password": PASSWORD}
        response = self.client.post("/api/v1/auth/login/", body, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["user"]["membership"]["role"], "employee")
        response = self.client.post("/api/v1/auth/login/", {**body, "role": "admin"}, format="json")
        self.assertEqual(response.status_code, 400)
        response = self.client.post(
            "/api/v1/auth/login/", {**body, "tenant": "does-not-exist"}, format="json"
        )
        self.assertEqual(response.status_code, 401)

    def test_membership_deactivation_preserves_other_tenant_access(self):
        with tenant_scope(self.b):
            token_b, _ = issue_token(self.first)
        token_a, _ = issue_token(self.first)
        result = self.client.post(f"/api/v1/accounts/{self.first.membership.pk}/deactivate/")
        self.assertEqual(result.status_code, 204)
        self.first.refresh_from_db()
        self.assertTrue(self.first.is_active)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + token_a)
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + token_b)
        self.assertEqual(self.client.get("/api/v1/accounts/").status_code, 200)

    def test_inactive_tenant_revokes_access(self):
        self.a.active = False
        self.a.save(update_fields=["active"])
        self.assertEqual(self.client.get("/api/v1/services/").status_code, 401)

    def test_same_phone_creates_distinct_customer_records(self):
        self.assertNotEqual(self.customer.pk, self.cb.pk)
        self.assertEqual(Customer.objects.get(phone=self.customer.phone).name, "Cliente")
        with tenant_scope(self.b):
            self.assertEqual(Customer.objects.get(phone=self.customer.phone).name, "Cliente B")

    def test_same_idempotency_key_does_not_collide_across_tenants(self):
        key = uuid.uuid4()
        first, _ = create_booking(
            actor=self.admin,
            customer=self.customer,
            professional=self.p,
            service=self.service,
            starts_at=self.start,
            key=key,
        )
        with tenant_scope(self.b):
            second, _ = create_booking(
                actor=self.first,
                customer=self.cb,
                professional=self.pb,
                service=self.sb,
                starts_at=self.start + timedelta(hours=2),
                key=key,
            )
        self.assertNotEqual(first.pk, second.pk)

    def test_invitation_existing_identity_requires_its_password(self):
        # Inviting an existing account cannot change its global credentials.
        with tenant_scope(self.b):
            Membership.objects.filter(user=self.second).delete()
            self.client.force_authenticate(self.first)
        result = self.client.post(
            "/api/v1/invitations/",
            {"email": self.second.email, "name": "Novo vínculo", "role": "employee"},
            format="json",
        )
        self.assertEqual(result.status_code, 201)
        data = {
            "tenant": "other",
            "email": self.second.email,
            "password": "Attacker!Password42",
            "invite_token": result.data["invite_token"],
        }
        self.client.force_authenticate(None)
        self.assertEqual(
            self.client.post("/api/v1/auth/accept-invitation/", data, format="json").status_code,
            401,
        )
        self.second.refresh_from_db()
        self.assertTrue(self.second.check_password(PASSWORD))
        data["password"] = PASSWORD
        self.assertEqual(
            self.client.post("/api/v1/auth/accept-invitation/", data, format="json").status_code,
            200,
        )

    def test_scoped_manager_fails_closed_without_context(self):
        activate(None)
        try:
            with self.assertRaises(PermissionDenied):
                Service.objects.count()
        finally:
            activate(self.a)

    def test_composite_foreign_key_prevents_cross_tenant_link(self):
        # Bypass model.save and the queryset on purpose to exercise the database boundary.
        with self.assertRaises(IntegrityError), transaction.atomic():
            with connection.cursor() as cursor:
                cursor.execute(
                    "INSERT INTO core_professionalservice (tenant_id, professional_id, service_id) VALUES (%s, %s, %s)",
                    [str(self.a.pk), str(self.p.pk), str(self.sb.pk)],
                )

    def test_token_cannot_bind_another_tenants_membership(self):
        with tenant_scope(self.b):
            member_b = self.admin.membership
        with self.assertRaises(IntegrityError), transaction.atomic():
            AccessToken.objects.create(
                digest="0" * 64,
                tenant=self.a,
                user=self.admin,
                membership=member_b,
                session_hash="x",
                expires_at=timezone.now() + timedelta(hours=1),
            )

    @patch.dict(
        os.environ, {"TEST_META_APP_SECRET": "secret-a", "OTHER_META_APP_SECRET": "secret-b"}
    )
    def test_webhook_signature_and_phone_number_are_tenant_specific(self):
        payload = {
            "object": "whatsapp_business_account",
            "entry": [
                {
                    "changes": [
                        {
                            "value": {
                                "metadata": {"phone_number_id": "123456789"},
                                "messages": [
                                    {
                                        "id": "tenant-message",
                                        "from": "5511777777777",
                                        "timestamp": str(int(timezone.now().timestamp())),
                                        "type": "text",
                                        "text": {"body": "Oi"},
                                    }
                                ],
                            }
                        }
                    ]
                }
            ],
        }
        raw = json.dumps(payload).encode()
        sig = "sha256=" + hmac.new(b"secret-a", raw, hashlib.sha256).hexdigest()
        self.assertEqual(
            self.client.post(
                "/api/v1/webhooks/whatsapp/other/",
                raw,
                content_type="application/json",
                HTTP_X_HUB_SIGNATURE_256=sig,
            ).status_code,
            403,
        )
        self.assertEqual(
            self.client.post(
                "/api/v1/webhooks/whatsapp/barber/",
                raw,
                content_type="application/json",
                HTTP_X_HUB_SIGNATURE_256=sig,
            ).status_code,
            200,
        )
        self.assertEqual(IncomingMessage.objects.count(), 1)
        with tenant_scope(self.b):
            self.assertEqual(IncomingMessage.objects.count(), 0)
            self.assertEqual(Conversation.objects.count(), 0)


class PostgreSQLRLSTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures()
        )
        cls.a = cls.p.tenant
        cls.b = Tenant.objects.create(slug="rls-other", name="Outro tenant")
        with tenant_scope(cls.b):
            cls.other = Service.objects.create(name="Hidden", duration_minutes=30, price=20)
        # CI database owner can create an unprivileged role solely for this test transaction.
        with connection.cursor() as cursor:
            cursor.execute("CREATE ROLE barber_rls_test NOLOGIN NOSUPERUSER NOBYPASSRLS")
            cursor.execute("GRANT USAGE ON SCHEMA public TO barber_rls_test")
            cursor.execute(
                "GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO barber_rls_test"
            )
        activate(cls.a)

    @contextmanager
    def runtime(self):
        with transaction.atomic():
            with connection.cursor() as cursor:
                cursor.execute("SET LOCAL ROLE barber_rls_test")
            try:
                yield
            finally:
                if not connection.needs_rollback:
                    with connection.cursor() as cursor:
                        cursor.execute("RESET ROLE")

    def test_rls_blocks_unscoped_select_without_context(self):
        with self.runtime():
            activate(None)
            self.assertEqual(Service.unscoped.count(), 0)
            activate(self.a)

    def test_rls_restricts_unscoped_select_update_and_insert(self):
        with self.runtime():
            activate(self.a)
            self.assertEqual(list(Service.unscoped.values_list("pk", flat=True)), [self.service.pk])
            self.assertEqual(Service.unscoped.filter(pk=self.other.pk).update(name="Hijacked"), 0)
            with self.assertRaises(DatabaseError), transaction.atomic():
                with connection.cursor() as cursor:
                    cursor.execute(
                        "INSERT INTO core_service (id, tenant_id, name, duration_minutes, price, active) VALUES (%s,%s,%s,%s,%s,%s)",
                        [str(uuid.uuid4()), str(self.b.pk), "Cross tenant", 30, 20, True],
                    )

    def test_rls_changes_context_safely_within_same_connection(self):
        with self.runtime():
            with tenant_scope(self.b):
                self.assertEqual(
                    list(Service.unscoped.values_list("pk", flat=True)), [self.other.pk]
                )
            self.assertEqual(list(Service.unscoped.values_list("pk", flat=True)), [self.service.pk])


class ProductionGuardTests(APITestCase):
    def test_production_rejects_privileged_runtime_before_login(self):
        from django.test import override_settings

        with override_settings(
            DEBUG=False, TENANT_ENFORCE_RUNTIME_SECURITY=True, SECURE_SSL_REDIRECT=False
        ):
            response = self.client.post(
                "/api/v1/auth/login/",
                {"tenant": "any", "email": "a@example.com", "password": "ignored"},
                format="json",
            )
        self.assertEqual(response.status_code, 503)
        self.assertEqual(
            response.data if hasattr(response, "data") else response.json(),
            {"errors": "Serviço indisponível."},
        )
