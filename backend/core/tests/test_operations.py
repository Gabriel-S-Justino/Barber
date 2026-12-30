import io
import os
import uuid
from datetime import timedelta
from unittest.mock import Mock, patch

from django.core.management import call_command
from django.core.management.base import CommandError
from django.db import DatabaseError, connection
from django.test import TestCase
from django.utils import timezone

from core.auth import issue_token
from core.checks import runtime_database_role
from core.models import (
    AccessToken,
    CalendarEntry,
    Conversation,
    IncomingMessage,
    Invitation,
    LoginWindow,
    Membership,
    Outbox,
    Tenant,
    User,
)
from core.scheduling import create_booking
from core.tenancy import tenant_scope

from .base import PASSWORD, fixtures


class OperatorCommandsTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )
        cls.a = cls.p.tenant

    def test_provision_existing_identity_and_new_identity(self):
        call_command(
            "provision_tenant",
            slug="new-unit",
            name="New Unit",
            owner_email=self.admin.email,
            no_input=True,
            stdout=io.StringIO(),
        )
        tenant = Tenant.objects.get(slug="new-unit")
        with tenant_scope(tenant):
            self.assertEqual(self.admin.role, "admin")
            self.assertEqual(Membership.objects.count(), 1)
        with patch(
            "core.management.commands.provision_tenant.getpass.getpass",
            side_effect=[PASSWORD, PASSWORD],
        ):
            call_command(
                "provision_tenant",
                slug="new-owner",
                name="Another",
                owner_email="new-owner@example.com",
                stdout=io.StringIO(),
            )
        self.assertTrue(User.objects.get(email="new-owner@example.com").check_password(PASSWORD))
        self.assertEqual(Tenant.objects.count(), 3)

    def test_provision_rejects_invalid_timezone_missing_identity_and_weak_password(self):
        for extra in [
            dict(
                slug="invalid-zone",
                name="X",
                owner_email=self.admin.email,
                time_zone="Invalid/Zone",
            ),
            dict(slug="no-user", name="X", owner_email="unknown@example.com", no_input=True),
        ]:
            with self.assertRaises(CommandError):
                call_command("provision_tenant", **extra, stdout=io.StringIO())
        with patch(
            "core.management.commands.provision_tenant.getpass.getpass",
            side_effect=["1234", "1234"],
        ):
            with self.assertRaises(CommandError):
                call_command(
                    "provision_tenant", slug="weak-owner", name="X", owner_email="new@example.com"
                )

    def test_whatsapp_references_only_and_configuration_errors(self):
        call_command(
            "configure_whatsapp",
            tenant="barber",
            phone_number_id="777888999",
            secret_prefix="SHOP_ALPHA",
            stdout=io.StringIO(),
        )
        self.a.refresh_from_db()
        self.assertEqual(self.a.whatsapp_secret_prefix, "SHOP_ALPHA")
        self.assertEqual(self.a.whatsapp_phone_id, "777888999")
        for slug, prefix in [("absent", "VALID_PREFIX"), ("barber", "../../invalid")]:
            with self.assertRaises(CommandError):
                call_command(
                    "configure_whatsapp", tenant=slug, phone_number_id="12345", secret_prefix=prefix
                )

    def test_grants_and_deployment_checks_under_runtime_role(self):
        self.assertEqual(runtime_database_role(None)[0].id, "core.E001")
        with connection.cursor() as cursor:
            cursor.execute(
                "CREATE ROLE barber_ops_runtime NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE"
            )
        call_command("grant_runtime", role="barber_ops_runtime", stdout=io.StringIO())
        with self.assertRaises(CommandError):
            call_command("grant_runtime", role="nonexistent-test-role")
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT has_table_privilege('barber_ops_runtime','core_auditevent','UPDATE')"
            )
            self.assertFalse(cursor.fetchone()[0])
            cursor.execute("SET LOCAL ROLE barber_ops_runtime")
            try:
                self.assertEqual(runtime_database_role(None), [])
            finally:
                cursor.execute("RESET ROLE")

    @patch("core.checks.connection.cursor", side_effect=DatabaseError)
    def test_deploy_check_fails_closed_when_database_cannot_be_verified(self, cursor):
        self.assertEqual(runtime_database_role(None)[0].id, "core.E003")

    def test_cleanup_traverses_tenants_and_preserves_bookings(self):
        create_booking(
            actor=self.admin,
            customer=self.customer,
            professional=self.p,
            service=self.service,
            starts_at=self.start,
            key=uuid.uuid4(),
        )
        raw, _ = issue_token(self.admin)
        AccessToken.objects.update(expires_at=timezone.now() - timedelta(days=1))
        LoginWindow.objects.create(key="0" * 64, started_at=timezone.now() - timedelta(days=2))
        b = Tenant.objects.create(slug="cleanup-other", name="B", active=False)
        for tenant in [self.a, b]:
            with tenant_scope(tenant):
                Conversation.objects.create(phone="+5511888888888")
                Conversation.objects.update(updated_at=timezone.now() - timedelta(days=2))
                IncomingMessage.objects.create(message_id="same-message")
                IncomingMessage.objects.update(received_at=timezone.now() - timedelta(days=15))
                Invitation.objects.create(
                    email="x@example.com",
                    name="X",
                    role="employee",
                    digest=str(tenant.pk),
                    expires_at=timezone.now() - timedelta(days=8),
                )
                Outbox.objects.create(
                    dedup_key="same-key",
                    recipient="+5511888888888",
                    text="Private",
                    next_attempt_at=timezone.now(),
                    sent_at=timezone.now() - timedelta(days=8),
                )
        call_command("cleanup_private_data", stdout=io.StringIO())
        self.assertEqual(AccessToken.objects.count(), 0)
        self.assertEqual(LoginWindow.objects.count(), 0)
        self.assertEqual(CalendarEntry.objects.count(), 1)
        for tenant in [self.a, b]:
            with tenant_scope(tenant):
                self.assertEqual(Conversation.objects.count(), 0)
                self.assertEqual(IncomingMessage.objects.count(), 0)
                self.assertEqual(Invitation.objects.count(), 0)
                self.assertEqual(Outbox.objects.get().recipient, "")
                self.assertEqual(Outbox.objects.get().text, "")

    @patch.dict(
        os.environ, {"TEST_META_ACCESS_TOKEN": "token-a", "OTHER_META_ACCESS_TOKEN": "token-b"}
    )
    @patch("core.management.commands.send_outbox.requests.post")
    def test_worker_uses_separate_number_credentials_and_queue_for_each_tenant(self, post):
        post.return_value = Mock(
            status_code=200, json=lambda: {"messages": [{"id": "provider-id"}]}
        )
        Conversation.objects.create(
            phone="+5511888888888", data={"last_timestamp": int(timezone.now().timestamp())}
        )
        Outbox.objects.create(
            dedup_key="same-key",
            recipient="+5511888888888",
            text="A",
            next_attempt_at=timezone.now(),
        )
        b = Tenant.objects.create(
            slug="worker-other",
            name="B",
            whatsapp_phone_id="777888999",
            whatsapp_secret_prefix="OTHER_META",
        )
        with tenant_scope(b):
            Conversation.objects.create(
                phone="+5511888888888", data={"last_timestamp": int(timezone.now().timestamp())}
            )
            Outbox.objects.create(
                dedup_key="same-key",
                recipient="+5511888888888",
                text="B",
                next_attempt_at=timezone.now(),
            )
        call_command("send_outbox", limit=1, stdout=io.StringIO())
        self.assertEqual(post.call_count, 2)
        calls = {c.kwargs["json"]["text"]["body"]: c for c in post.call_args_list}
        self.assertIn("/123456789/messages", calls["A"].args[0])
        self.assertEqual(calls["A"].kwargs["headers"]["Authorization"], "Bearer token-a")
        self.assertIn("/777888999/messages", calls["B"].args[0])
        self.assertEqual(calls["B"].kwargs["headers"]["Authorization"], "Bearer token-b")
        self.assertIsNotNone(Outbox.objects.get().sent_at)
        with tenant_scope(b):
            self.assertIsNotNone(Outbox.objects.get().sent_at)

    @patch("core.management.commands.send_outbox.requests.post")
    def test_outbox_stale_messages_are_not_sent(self, post):
        Outbox.objects.create(
            dedup_key="stale",
            recipient="+5511888888888",
            text="Old",
            next_attempt_at=timezone.now(),
        )
        Outbox.objects.update(created_at=timezone.now() - timedelta(hours=24))
        from core.management.commands.send_outbox import send_one

        self.assertTrue(send_one())
        self.assertIsNotNone(Outbox.objects.get().failed_at)
        post.assert_not_called()

    def test_deploy_check_detects_disabled_tenant_policy(self):
        with connection.cursor() as cursor:
            cursor.execute(
                "CREATE ROLE barber_policy_runtime NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE"
            )
        call_command("grant_runtime", role="barber_policy_runtime", stdout=io.StringIO())
        with connection.cursor() as cursor:
            cursor.execute("ALTER TABLE core_invitation DISABLE ROW LEVEL SECURITY")
            cursor.execute("SET LOCAL ROLE barber_policy_runtime")
            try:
                self.assertEqual(runtime_database_role(None)[0].id, "core.E002")
            finally:
                cursor.execute("RESET ROLE")

    @patch("core.management.commands.send_outbox.requests.post")
    def test_fresh_notification_cannot_send_outside_last_inbound_window(self, post):
        Conversation.objects.create(
            phone="+5511888888888",
            data={"last_timestamp": int((timezone.now() - timedelta(hours=24)).timestamp())},
        )
        Outbox.objects.create(
            dedup_key="outside-window",
            recipient="+5511888888888",
            text="Cancelamento",
            next_attempt_at=timezone.now(),
        )
        from core.management.commands.send_outbox import send_one

        self.assertTrue(send_one())
        self.assertIsNotNone(Outbox.objects.get().failed_at)
        post.assert_not_called()
