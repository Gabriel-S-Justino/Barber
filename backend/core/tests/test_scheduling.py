import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import time, timedelta
from threading import Barrier

from django.db import IntegrityError, OperationalError, connection, connections, transaction
from django.test import TestCase, TransactionTestCase
from django.test.utils import CaptureQueriesContext
from rest_framework.exceptions import APIException, PermissionDenied

from core.errors import Conflict
from core.models import CalendarEntry, Professional, Service, WorkingHour
from core.scheduling import availability, available, create_block, create_booking, transition

from .base import fixtures


class SchedulingTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures()
        )

    def book(self, **kw):
        return create_booking(
            **{
                "actor": self.admin,
                "customer": self.customer,
                "professional": self.p,
                "service": self.service,
                "starts_at": self.start,
                "key": uuid.uuid4(),
                **kw,
            }
        )[0]

    def test_overlap_denied_adjacent_allowed(self):
        self.book()
        with self.assertRaises(Conflict):
            self.book(starts_at=self.start + timedelta(minutes=15))
        self.book(starts_at=self.start + timedelta(minutes=45))
        self.assertEqual(CalendarEntry.objects.count(), 2)

    def test_database_excludes_overlap_without_service_layer(self):
        self.book()
        with self.assertRaises(IntegrityError), transaction.atomic():
            CalendarEntry.objects.create(
                professional=self.p,
                kind="block",
                starts_at=self.start,
                ends_at=self.start + timedelta(minutes=10),
            )

    def test_invalid_times(self):
        for start in [
            self.start.replace(hour=8),
            self.start.replace(hour=18, minute=30),
            self.start.replace(minute=1),
            self.start - timedelta(days=4),
            self.start + timedelta(days=100),
        ]:
            with self.assertRaises(APIException):
                self.book(starts_at=start)

    def test_cancellation_releases_interval_and_is_idempotent(self):
        entry = self.book()
        transition(actor=self.admin, entry_id=entry.pk, status="cancelled")
        transition(actor=self.admin, entry_id=entry.pk, status="cancelled")
        self.book()
        self.assertEqual(CalendarEntry.objects.count(), 2)

    def test_cancelled_booking_cannot_be_transferred_or_completed(self):
        entry = self.book()
        transition(actor=self.admin, entry_id=entry.pk, status="cancelled")
        with self.assertRaises(Conflict):
            transition(actor=self.admin, entry_id=entry.pk, destination=self.q)
        with self.assertRaises(Conflict):
            transition(actor=self.admin, entry_id=entry.pk, status="completed")

    def test_block_excludes_booking_and_vice_versa(self):
        create_block(
            actor=self.admin,
            professional=self.p,
            starts_at=self.start,
            ends_at=self.start + timedelta(hours=1),
            reason="Almoço",
        )
        with self.assertRaises(Conflict):
            self.book()
        self.book(professional=self.q)
        with self.assertRaises(Conflict):
            create_block(
                actor=self.admin,
                professional=self.q,
                starts_at=self.start,
                ends_at=self.start + timedelta(hours=1),
                reason="Pausa",
            )

    def test_service_qualification_and_active_status(self):
        self.p.services.clear()
        with self.assertRaises(Conflict):
            self.book()
        self.p.services.add(self.service)
        self.service.active = False
        self.service.save()
        with self.assertRaises(Conflict):
            self.book()

    def test_lunch_break_is_respected(self):
        self.p.working_hours.all().delete()
        WorkingHour.objects.create(
            professional=self.p, weekday=self.start.weekday(), opens_at=time(9), closes_at=time(12)
        )
        WorkingHour.objects.create(
            professional=self.p, weekday=self.start.weekday(), opens_at=time(13), closes_at=time(19)
        )
        self.assertFalse(available(self.p, self.service, self.start.replace(hour=11, minute=30)))
        self.assertFalse(available(self.p, self.service, self.start.replace(hour=12)))
        self.assertTrue(available(self.p, self.service, self.start.replace(hour=13)))

    def test_transfer_preserves_original_duration_after_catalogue_change(self):
        entry = self.book()
        self.service.duration_minutes = 90
        self.service.save()
        self.book(professional=self.q, starts_at=self.start + timedelta(minutes=45))
        result = transition(actor=self.admin, entry_id=entry.pk, destination=self.q)
        self.assertEqual(result.ends_at, self.start + timedelta(minutes=45))
        self.assertEqual(result.duration_minutes, 45)

    def test_domain_rejects_employee_cross_access(self):
        with self.assertRaises(PermissionDenied):
            self.book(actor=self.second)
        item = self.book()
        with self.assertRaises(PermissionDenied):
            transition(actor=self.second, entry_id=item.pk, status="cancelled")

    def test_availability_queries_are_bounded_and_contain_no_customers(self):
        self.book()
        from core.models import Professional

        with CaptureQueriesContext(connection) as queries:
            data = availability(self.start.date(), self.service, Professional.objects.all())
        self.assertLessEqual(len(queries), 7, "\n".join(q["sql"] for q in queries))
        slot = next(s for s in data if s["starts_at"] == self.start.isoformat())
        self.assertEqual([p["id"] for p in slot["professionals"]], [str(self.q.pk)])
        self.assertNotIn("phone", str(data))

    def test_price_integrity_and_customer_fk_are_database_enforced(self):
        self.book()
        with self.assertRaises(IntegrityError), transaction.atomic():
            Service.objects.create(name="Invalid", duration_minutes=30, price=-1)
        from django.db.models.deletion import ProtectedError

        with self.assertRaises(ProtectedError):
            self.customer.delete()


class ConcurrentBookingTests(TransactionTestCase):
    def setUp(self):
        (
            self.admin,
            self.first,
            self.second,
            self.p,
            self.q,
            self.service,
            self.customer,
            self.start,
        ) = fixtures()

    def race(self, calls):
        barrier = Barrier(len(calls))

        def run(call):
            connections.close_all()
            try:
                barrier.wait(timeout=10)
                from core.tenancy import tenant_scope

                with tenant_scope(self.p.tenant):
                    return call()
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=len(calls)) as pool:
            return list(pool.map(run, calls))

    def reserve(self, key):
        try:
            _, created = create_booking(
                actor=self.admin,
                customer=self.customer,
                professional=self.p,
                service=self.service,
                starts_at=self.start,
                key=key,
            )
            return "created" if created else "replayed"
        except Conflict:
            return "conflict"

    def test_simultaneous_confirmations_only_one_succeeds(self):
        result = self.race([lambda: self.reserve(uuid.uuid4()), lambda: self.reserve(uuid.uuid4())])
        self.assertCountEqual(result, ["created", "conflict"])
        self.assertEqual(CalendarEntry.objects.count(), 1)

    def test_simultaneous_same_key_is_idempotent(self):
        key = uuid.uuid4()
        result = self.race([lambda: self.reserve(key), lambda: self.reserve(key)])
        self.assertCountEqual(result, ["created", "replayed"])
        self.assertEqual(CalendarEntry.objects.count(), 1)

    def test_database_alone_rejects_concurrent_overlapping_blocks(self):
        def insert():
            try:
                with transaction.atomic():
                    CalendarEntry.objects.create(
                        kind="block",
                        professional=self.p,
                        starts_at=self.start,
                        ends_at=self.start + timedelta(hours=1),
                    )
                return "created"
            except (IntegrityError, OperationalError) as exc:
                if (
                    isinstance(exc, OperationalError)
                    and getattr(exc.__cause__, "sqlstate", None) != "40P01"
                ):
                    raise
                return "conflict"

        self.assertCountEqual(self.race([insert, insert]), ["created", "conflict"])


class DaylightSavingTests(TestCase):
    def test_duration_is_elapsed_time_across_a_dst_gap(self):
        from datetime import UTC, datetime
        from unittest.mock import patch
        from zoneinfo import ZoneInfo

        from core.tenancy import activate

        admin, first, second, p, q, service, customer, _ = fixtures()
        tenant = p.tenant
        tenant.time_zone = "America/New_York"
        tenant.save()
        activate(tenant)
        p.working_hours.all().delete()
        WorkingHour.objects.create(professional=p, weekday=6, opens_at=time(1), closes_at=time(4))
        start = datetime(2027, 3, 14, 1, 45, tzinfo=ZoneInfo("America/New_York"))
        with patch("core.scheduling.timezone.now", return_value=datetime(2027, 3, 1, tzinfo=UTC)):
            slots = availability(start.date(), service, Professional.objects.filter(pk=p.pk))
            self.assertFalse(any("T02:" in slot["starts_at"] for slot in slots))
            entry, _ = create_booking(
                actor=admin,
                customer=customer,
                professional=p,
                service=service,
                starts_at=start,
                key=uuid.uuid4(),
            )
        self.assertEqual(entry.ends_at - entry.starts_at.astimezone(UTC), timedelta(minutes=45))
        self.assertEqual(entry.ends_at.astimezone(ZoneInfo(tenant.time_zone)).hour, 3)
