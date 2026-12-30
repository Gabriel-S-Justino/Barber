import uuid
from datetime import timedelta

from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITestCase

from core.auth import digest, issue_token
from core.models import (
    AccessToken,
    AuditEvent,
    CalendarEntry,
    Professional,
    User,
)

from .base import PASSWORD, ScopedAPIClient, fixtures


class APIAccessTests(APITestCase):
    client_class = ScopedAPIClient

    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures()
        )

    def setUp(self):
        self.client.force_authenticate(self.admin)

    def payload(self, **extra):
        return {
            "customer_name": "Cliente",
            "customer_phone": self.customer.phone,
            "professional": str(self.p.pk),
            "service": str(self.service.pk),
            "starts_at": self.start.isoformat(),
            "idempotency_key": str(uuid.uuid4()),
            **extra,
        }

    def book(self, **extra):
        response = self.client.post("/api/v1/appointments/", self.payload(**extra), format="json")
        self.assertEqual(response.status_code, 201, response.data)
        return response.data

    def test_anonymous_cannot_read_or_write(self):
        self.client.force_authenticate(None)
        for url in [
            "accounts/",
            "professionals/",
            "services/",
            "customers/",
            "appointments/",
            "audit/",
            "auth/me/",
            "schema/",
        ]:
            self.assertEqual(self.client.get("/api/v1/" + url).status_code, 401, url)
        self.assertEqual(
            self.client.post("/api/v1/appointments/", self.payload(), format="json").status_code,
            401,
        )

    def test_employee_list_is_scoped_and_direct_access_hidden(self):
        a = self.book()
        b = self.book(professional=str(self.q.pk))
        self.client.force_authenticate(self.first)
        result = self.client.get(
            "/api/v1/appointments/", {"start_date": self.start.date().isoformat()}
        )
        self.assertEqual([item["id"] for item in result.data["results"]], [a["id"]])
        self.assertEqual(self.client.get(f"/api/v1/appointments/{b['id']}/").status_code, 404)
        self.assertEqual(self.client.get(f"/api/v1/professionals/{self.q.pk}/").status_code, 404)
        self.assertEqual(self.client.get("/api/v1/professionals/").data["count"], 1)

    def test_employee_cannot_book_other_professional(self):
        self.client.force_authenticate(self.first)
        response = self.client.post(
            "/api/v1/appointments/", self.payload(professional=str(self.q.pk)), format="json"
        )
        self.assertEqual(response.status_code, 403)
        self.assertFalse(CalendarEntry.objects.exists())

    def test_employee_cannot_transfer(self):
        item = self.book()
        self.client.force_authenticate(self.first)
        result = self.client.post(
            f"/api/v1/appointments/{item['id']}/transfer/",
            {"professional": str(self.q.pk)},
            format="json",
        )
        self.assertEqual(result.status_code, 403)

    def test_employee_cannot_administer(self):
        self.client.force_authenticate(self.first)
        for url in ["accounts/", "customers/", "audit/"]:
            self.assertEqual(self.client.get("/api/v1/" + url).status_code, 403)
        self.assertEqual(
            self.client.post(
                "/api/v1/services/",
                {"name": "X", "price": "1", "duration_minutes": 30},
                format="json",
            ).status_code,
            403,
        )
        self.assertEqual(
            self.client.patch(
                f"/api/v1/professionals/{self.p.pk}/", {"active": False}, format="json"
            ).status_code,
            403,
        )

    def test_employee_can_book_and_cancel_own(self):
        self.client.force_authenticate(self.first)
        item = self.book()
        response = self.client.post(
            f"/api/v1/appointments/{item['id']}/status/", {"status": "cancelled"}, format="json"
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["status"], "cancelled")

    def test_client_cannot_set_price_source_role_status(self):
        for key, value in [
            ("price", "0.01"),
            ("source", "whatsapp"),
            ("role", "admin"),
            ("status", "completed"),
            ("ends_at", self.start.isoformat()),
        ]:
            response = self.client.post(
                "/api/v1/appointments/", self.payload(**{key: value}), format="json"
            )
            self.assertEqual(response.status_code, 400, key)
        self.assertFalse(CalendarEntry.objects.exists())

    def test_price_and_duration_are_server_snapshots(self):
        item = self.book()
        self.service.price = "99.00"
        self.service.duration_minutes = 90
        self.service.save()
        result = self.client.get(f"/api/v1/appointments/{item['id']}/")
        self.assertEqual(result.data["price"], "50.00")
        self.assertEqual(result.data["duration_minutes"], 45)

    def test_idempotent_create_and_mismatched_replay(self):
        data = self.payload()
        first = self.client.post("/api/v1/appointments/", data, format="json")
        second = self.client.post("/api/v1/appointments/", data, format="json")
        self.assertEqual(first.status_code, 201)
        self.assertEqual(second.status_code, 200)
        self.assertEqual(first.data["id"], second.data["id"])
        data["professional"] = str(self.q.pk)
        self.assertEqual(
            self.client.post("/api/v1/appointments/", data, format="json").status_code, 409
        )
        self.assertEqual(CalendarEntry.objects.count(), 1)

    def test_bad_phone_and_uuid_are_rejected(self):
        for data in [
            self.payload(customer_phone="11999999999"),
            self.payload(idempotency_key="anything"),
        ]:
            self.assertEqual(
                self.client.post("/api/v1/appointments/", data, format="json").status_code, 400
            )

    def test_unauthorized_filter_denied(self):
        self.client.force_authenticate(self.first)
        response = self.client.get(
            "/api/v1/availability/",
            {
                "date": self.start.date(),
                "service": str(self.service.pk),
                "professional": str(self.q.pk),
            },
        )
        self.assertEqual(response.status_code, 403)

    def test_admin_transfer_is_audited(self):
        item = self.book()
        response = self.client.post(
            f"/api/v1/appointments/{item['id']}/transfer/",
            {"professional": str(self.q.pk)},
            format="json",
        )
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["professional"], self.q.pk)
        event = AuditEvent.objects.get(action="booking.transferred")
        self.assertEqual(event.actor, self.admin.membership)
        self.assertEqual(event.changes, {"before": str(self.p.pk), "after": str(self.q.pk)})

    def test_conflicting_transfer_preserves_original(self):
        item = self.book()
        self.book(professional=str(self.q.pk))
        response = self.client.post(
            f"/api/v1/appointments/{item['id']}/transfer/",
            {"professional": str(self.q.pk)},
            format="json",
        )
        self.assertEqual(response.status_code, 409)
        self.assertEqual(CalendarEntry.objects.get(pk=item["id"]).professional_id, self.p.pk)
        self.assertFalse(AuditEvent.objects.filter(action="booking.transferred").exists())

    def test_out_of_range_calendar_query_is_rejected(self):
        response = self.client.get(
            "/api/v1/appointments/", {"start_date": "2026-01-01", "end_date": "2026-06-01"}
        )
        self.assertEqual(response.status_code, 400)

    def test_invitation_creates_employee_only_after_password_acceptance(self):
        data = {"email": "new@example.com", "name": "Novo", "role": "employee"}
        response = self.client.post("/api/v1/invitations/", data, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        raw = response.data["invite_token"]
        self.client.force_authenticate(None)
        accept = {
            "tenant": "barber",
            "email": data["email"],
            "password": "1234",
            "invite_token": raw,
        }
        self.assertEqual(
            self.client.post("/api/v1/auth/accept-invitation/", accept, format="json").status_code,
            400,
        )
        accept["password"] = PASSWORD
        response = self.client.post("/api/v1/auth/accept-invitation/", accept, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertNotIn("password", response.data)
        self.assertTrue(Professional.objects.filter(membership__user__email=data["email"]).exists())
        self.assertEqual(
            self.client.post("/api/v1/auth/accept-invitation/", accept, format="json").status_code,
            401,
        )

    def test_deactivation_revokes_sessions_and_self_deactivation_denied(self):
        raw, _ = issue_token(self.first)
        result = self.client.post(f"/api/v1/accounts/{self.first.membership.pk}/deactivate/")
        self.assertEqual(result.status_code, 204)
        self.assertFalse(AccessToken.objects.filter(digest=digest(raw)).exists())
        self.assertEqual(
            self.client.post(
                f"/api/v1/accounts/{self.admin.membership.pk}/deactivate/"
            ).status_code,
            400,
        )

    def test_working_hours_validation_and_replacement(self):
        url = f"/api/v1/professionals/{self.p.pk}/hours/"
        rows = [
            {"weekday": 1, "opens_at": "09:00", "closes_at": "12:00"},
            {"weekday": 1, "opens_at": "11:00", "closes_at": "18:00"},
        ]
        self.assertEqual(self.client.put(url, {"hours": rows}, format="json").status_code, 400)
        rows[1]["opens_at"] = "13:00"
        self.assertEqual(self.client.put(url, {"hours": rows}, format="json").status_code, 200)
        self.assertEqual(self.p.working_hours.count(), 2)

    def test_completed_before_end_is_rejected(self):
        item = self.book()
        response = self.client.post(
            f"/api/v1/appointments/{item['id']}/status/", {"status": "completed"}, format="json"
        )
        self.assertEqual(response.status_code, 409)

    def test_deleted_related_entities_are_protected(self):
        self.book()
        self.assertEqual(
            self.client.delete(f"/api/v1/services/{self.service.pk}/").status_code, 405
        )


class AuthenticationTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )

    def login(self, password=PASSWORD, email="owner@example.com"):
        return self.client.post(
            "/api/v1/auth/login/",
            {"tenant": "barber", "email": email, "password": password},
            format="json",
        )

    def test_login_hashes_token_and_logout_revokes(self):
        result = self.login()
        self.assertEqual(result.status_code, 200, result.data)
        token = result.data["token"]
        self.assertEqual(result["Cache-Control"], "no-store")
        self.assertFalse(AccessToken.objects.filter(digest=token).exists())
        self.assertTrue(AccessToken.objects.filter(digest=digest(token)).exists())
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + token)
        self.assertEqual(self.client.get("/api/v1/auth/me/").status_code, 200)
        self.assertEqual(self.client.post("/api/v1/auth/logout/").status_code, 204)
        self.assertEqual(self.client.get("/api/v1/auth/me/").status_code, 401)

    def test_generic_login_error(self):
        first = self.login(password="wrong").data
        second = self.login(email="absent@example.com", password="wrong").data
        self.assertEqual(first, second)

    def test_login_limit_persists_and_cannot_be_bypassed_by_forwarded_header(self):
        for _ in range(10):
            self.assertEqual(
                self.login(email="absent@example.com", password="wrong").status_code, 401
            )
        self.client.credentials(HTTP_X_FORWARDED_FOR="9.9.9.9")
        self.assertEqual(self.login(email="absent@example.com", password="wrong").status_code, 429)

    def test_expired_token_rejected(self):
        token, _ = issue_token(self.admin)
        AccessToken.objects.filter(user=self.admin).update(
            expires_at=timezone.now() - timedelta(seconds=1)
        )
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + token)
        self.assertEqual(self.client.get("/api/v1/auth/me/").status_code, 401)

    def test_inactive_account_rejected(self):
        self.admin.is_active = False
        self.admin.save()
        self.assertEqual(self.login().status_code, 401)

    def test_password_change_revokes_all_sessions(self):
        a, _ = issue_token(self.admin)
        issue_token(self.admin)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + a)
        self.assertEqual(
            self.client.post(
                "/api/v1/auth/password/",
                {"current_password": PASSWORD, "new_password": "simple"},
                format="json",
            ).status_code,
            400,
        )
        self.assertEqual(
            self.client.post(
                "/api/v1/auth/password/",
                {"current_password": PASSWORD, "new_password": "New!LongPassword42"},
                format="json",
            ).status_code,
            204,
        )
        self.assertEqual(AccessToken.objects.count(), 0)
        self.assertEqual(self.client.get("/api/v1/auth/me/").status_code, 401)

    def test_session_count_is_bounded(self):
        for _ in range(7):
            self.login()
        self.assertEqual(AccessToken.objects.count(), 5)

    @override_settings(PASSWORD_HASHERS=["django.contrib.auth.hashers.Argon2PasswordHasher"])
    def test_argon2_is_used_in_real_configuration(self):
        user = User.objects.create_user("argon@example.com", PASSWORD)
        self.assertTrue(user.password.startswith("argon2$"))
        self.assertTrue(user.check_password(PASSWORD))


class AdditionalSecurityTests(APITestCase):
    client_class = ScopedAPIClient

    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures(PASSWORD)
        )

    def test_admin_command_password_change_invalidates_existing_token(self):
        raw, _ = issue_token(self.admin)
        self.admin.set_password("Changed!ByAdmin42")
        self.admin.save(update_fields=["password"])
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
        self.assertEqual(self.client.get("/api/v1/auth/me/").status_code, 401)

    def test_datetime_requires_explicit_offset(self):
        self.client.force_authenticate(self.admin)
        payload = {
            "customer_name": "Cliente",
            "customer_phone": "+5511777777777",
            "professional": str(self.p.pk),
            "service": str(self.service.pk),
            "starts_at": self.start.replace(tzinfo=None).isoformat(),
            "idempotency_key": str(uuid.uuid4()),
        }
        self.assertEqual(
            self.client.post("/api/v1/appointments/", payload, format="json").status_code, 400
        )

    def test_changed_customer_name_replay_is_rejected(self):
        self.client.force_authenticate(self.admin)
        payload = {
            "customer_name": "Cliente",
            "customer_phone": "+5511777777777",
            "professional": str(self.p.pk),
            "service": str(self.service.pk),
            "starts_at": self.start.isoformat(),
            "idempotency_key": str(uuid.uuid4()),
        }
        self.assertEqual(
            self.client.post("/api/v1/appointments/", payload, format="json").status_code, 201
        )
        payload["customer_name"] = "Outro nome"
        self.assertEqual(
            self.client.post("/api/v1/appointments/", payload, format="json").status_code, 409
        )

    def test_summary_admin_only_and_exact_decimals(self):
        self.client.force_authenticate(self.first)
        self.assertEqual(self.client.get("/api/v1/reports/summary/").status_code, 403)
        self.client.force_authenticate(self.admin)
        from core.scheduling import create_booking

        create_booking(
            actor=self.admin,
            customer=self.customer,
            professional=self.p,
            service=self.service,
            starts_at=self.start,
            key=uuid.uuid4(),
        )
        result = self.client.get("/api/v1/reports/summary/", {"start_date": self.start.date()})
        self.assertEqual(result.status_code, 200)
        self.assertEqual(result.data["scheduled_amount"], "50.00")
        self.assertEqual(result.data["completed_amount"], "0.00")
        self.assertEqual(result["Cache-Control"], "no-store")
        self.assertEqual(result["X-Frame-Options"], "DENY")
        self.assertEqual(result["X-Content-Type-Options"], "nosniff")

    def test_page_parameter_is_accepted_for_calendar(self):
        self.client.force_authenticate(self.admin)
        response = self.client.get("/api/v1/appointments/", {"page": 1})
        self.assertEqual(response.status_code, 200)

    def test_account_cannot_inject_superuser_flag(self):
        self.client.force_authenticate(self.admin)
        data = {
            "email": "new@example.com",
            "name": "New",
            "role": "employee",
            "password": PASSWORD,
            "is_superuser": True,
        }
        self.assertEqual(
            self.client.post("/api/v1/invitations/", data, format="json").status_code, 400
        )
