"""Authoritative rules shared by REST and the WhatsApp conversation."""

import hashlib
import json
from datetime import UTC, datetime, timedelta
from zoneinfo import ZoneInfo

from django.conf import settings
from django.db import IntegrityError, OperationalError, connection, transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from .errors import Conflict
from .models import (
    AuditEvent,
    CalendarEntry,
    IdempotencyRecord,
    Outbox,
    PlatformAuditEvent,
    Professional,
    Service,
    WorkingHour,
)
from .tenancy import current_tenant, platform_delegated


def audit(actor, action, obj, **changes):
    if actor and platform_delegated(actor):
        PlatformAuditEvent.objects.create(
            actor=actor,
            tenant=current_tenant(),
            action="tenant." + action,
            object_id=str(obj.pk),
            changes=changes,
        )
        changes = {**changes, "platform_actor_id": actor.pk}
    AuditEvent.objects.create(
        actor=actor.membership if actor else None,
        action=action,
        object_id=str(obj.pk),
        changes=changes,
    )


def authorize(actor, professional_id):
    if not Professional.objects.filter(pk=professional_id).exists():
        raise PermissionDenied("Sem acesso a esta agenda.")
    if actor is None:  # Only trusted, signed webhook calls use the system actor.
        return
    if not actor.is_active or (
        actor.role != "admin"
        and not Professional.objects.filter(
            pk=professional_id, membership__user=actor, membership__active=True, active=True
        ).exists()
    ):
        raise PermissionDenied("Sem acesso a esta agenda.")


def advisory_lock(scope):
    key = int.from_bytes(hashlib.sha256(scope.encode()).digest()[:8], "big", signed=True)
    with connection.cursor() as cursor:
        cursor.execute("SELECT pg_advisory_xact_lock(%s)", [key])


def local(dt):
    return timezone.localtime(dt, ZoneInfo(current_tenant().time_zone))


def validate_future(start):
    if timezone.is_naive(start):
        raise ValidationError("Informe data e hora com fuso horário.")
    if start <= timezone.now() or start > timezone.now() + timedelta(
        days=settings.BOOKING_HORIZON_DAYS
    ):
        raise ValidationError("Data fora do período permitido (futuro, até 90 dias).")


def available(professional, service, start, *, exclude=None, hours=None, entries=None):
    if not professional.active or not professional.user.is_active or not service.active:
        return False
    if service.pk not in {s.pk for s in professional.services.all()}:
        return False
    end = start.astimezone(UTC) + timedelta(minutes=service.duration_minutes)
    here, there = local(start), local(end)
    if start <= timezone.now() or start > timezone.now() + timedelta(
        days=settings.BOOKING_HORIZON_DAYS
    ):
        return False
    if here.minute % 15 or here.second or here.microsecond or here.date() != there.date():
        return False
    hours = (
        hours if hours is not None else professional.working_hours.filter(weekday=here.weekday())
    )
    if not any(
        h.weekday == here.weekday() and h.opens_at <= here.time() and h.closes_at >= there.time()
        for h in hours
    ):
        return False
    if entries is not None:
        return not any(e.pk != exclude and e.starts_at < end and e.ends_at > start for e in entries)
    overlaps = professional.entries.exclude(status="cancelled").filter(
        starts_at__lt=end, ends_at__gt=start
    )
    if exclude:
        overlaps = overlaps.exclude(pk=exclude)
    return not overlaps.exists()


def availability(day, service, professionals):
    if day < local(timezone.now()).date() or day > local(timezone.now()).date() + timedelta(
        days=settings.BOOKING_HORIZON_DAYS
    ):
        raise ValidationError("Data fora do período permitido.")
    zone = ZoneInfo(current_tenant().time_zone)
    begin = datetime.combine(day, datetime.min.time(), zone)
    end = begin + timedelta(days=1)
    result = {}
    # Bound queries to one day and prefetch configuration; never return client PII.
    for p in professionals.select_related("membership__user").prefetch_related(
        "working_hours", "services"
    ):
        if not service.active or service not in p.services.all():
            continue
        hours = list(p.working_hours.all())
        entries = list(
            p.entries.exclude(status="cancelled").filter(starts_at__lt=end, ends_at__gt=begin)
        )
        for minute in range(0, 24 * 60, 15):
            wall = begin + timedelta(minutes=minute)
            start = wall.astimezone(UTC)
            # ZoneInfo permits constructing nonexistent wall times; do not offer them.
            if local(start).replace(tzinfo=None) != wall.replace(tzinfo=None):
                continue
            if available(p, service, start, hours=hours, entries=entries):
                result.setdefault(local(start).isoformat(), []).append(
                    {"id": str(p.pk), "name": p.name}
                )
    return [{"starts_at": k, "professionals": v} for k, v in sorted(result.items())]


def enqueue(entry, event):
    if entry.kind != "booking" or entry.source != "whatsapp":
        return
    labels = {
        "created": "confirmado",
        "cancelled": "cancelado",
        "transferred": "transferido",
        "completed": "concluído",
        "no_show": "encerrado como não comparecimento",
    }
    Outbox.objects.create(
        dedup_key=f"booking:{entry.pk}:{event}:{entry.updated_at.isoformat()}",
        recipient=entry.customer.phone,
        text=f"Agendamento {labels[event]}: {entry.service_name}, {local(entry.starts_at):%d/%m/%Y %H:%M}, {entry.professional.name}.",
        next_attempt_at=timezone.now(),
    )


def create_booking(
    *, actor, customer, professional, service, starts_at, key, source="internal", request_name=None
):
    authorize(actor, professional.pk)
    scope = f"user:{actor.pk}" if actor else "whatsapp"
    payload = [
        str(customer.pk),
        str(professional.pk),
        str(service.pk),
        starts_at.isoformat(),
        source,
        request_name if request_name is not None else customer.name,
    ]
    fingerprint = hashlib.sha256(json.dumps(payload).encode()).hexdigest()
    try:
        with transaction.atomic():
            advisory_lock(f"{scope}:{key}")
            previous = (
                IdempotencyRecord.objects.filter(scope=scope, key=key)
                .select_related("entry")
                .first()
            )
            if previous:
                if previous.fingerprint != fingerprint:
                    raise Conflict("Chave de idempotência reutilizada com dados diferentes.")
                authorize(actor, previous.entry.professional_id)
                return previous.entry, False
            p = (
                Professional.objects.select_for_update(of=("self",))
                .select_related("membership__user")
                .get(pk=professional.pk)
            )
            # Lock the current catalogue row; never trust client price or duration.
            s = Service.objects.select_for_update().get(pk=service.pk)
            validate_future(starts_at)
            if not available(p, s, starts_at):
                raise Conflict()
            entry = CalendarEntry.objects.create(
                professional=p,
                service=s,
                customer=customer,
                starts_at=starts_at,
                ends_at=starts_at.astimezone(UTC) + timedelta(minutes=s.duration_minutes),
                price=s.price,
                duration_minutes=s.duration_minutes,
                service_name=s.name,
                created_by=actor.membership if actor else None,
                source=source,
            )
            IdempotencyRecord.objects.create(
                scope=scope, key=key, fingerprint=fingerprint, entry=entry
            )
            audit(actor, "booking.created", entry, professional=str(p.pk))
            enqueue(entry, "created")
            return entry, True
    except (IntegrityError, OperationalError) as exc:
        if isinstance(exc, OperationalError) and getattr(exc.__cause__, "sqlstate", None) not in {
            "40P01",
            "40001",
        }:
            raise
        raise Conflict() from None


def transition(*, actor, entry_id, status=None, destination=None):
    try:
        with transaction.atomic():
            entry = (
                CalendarEntry.objects.select_for_update(of=("self",))
                .select_related("customer", "service", "professional")
                .get(pk=entry_id)
            )
            authorize(actor, entry.professional_id)
            if destination is not None:
                if actor is None or actor.role != "admin":
                    raise PermissionDenied("Somente admin pode transferir agendamentos.")
                if (
                    entry.kind != "booking"
                    or entry.status != "confirmed"
                    or entry.starts_at <= timezone.now()
                ):
                    raise Conflict(
                        "Somente agendamentos confirmados e futuros podem ser transferidos."
                    )
                if destination.pk == entry.professional_id:
                    raise ValidationError("Escolha outro profissional.")
                locked = {
                    p.pk: p
                    for p in Professional.objects.select_for_update(of=("self",))
                    .select_related("membership__user")
                    .filter(pk__in=[entry.professional_id, destination.pk])
                    .order_by("pk")
                }
                target = locked[destination.pk]
                # Use original duration even if catalogue was changed since booking.
                snapshot = Service(
                    pk=entry.service_id,
                    duration_minutes=entry.duration_minutes,
                    active=entry.service.active,
                )
                if not available(target, snapshot, entry.starts_at, exclude=entry.pk):
                    raise Conflict()
                before = str(entry.professional_id)
                entry.professional = target
                event = "transferred"
                changes = {"before": before, "after": str(target.pk)}
            else:
                if entry.status == status:
                    return entry
                if entry.status != "confirmed" or status not in [
                    "cancelled",
                    "completed",
                    "no_show",
                ]:
                    raise Conflict("Transição de estado inválida.")
                if status != "cancelled" and (
                    entry.kind == "block" or entry.ends_at > timezone.now()
                ):
                    raise Conflict("O atendimento ainda não terminou.")
                entry.status = status
                event, changes = status, {"status": status}
            entry.save()
            audit(actor, f"booking.{event}", entry, **changes)
            enqueue(entry, event)
            return entry
    except (IntegrityError, OperationalError) as exc:
        if isinstance(exc, OperationalError) and getattr(exc.__cause__, "sqlstate", None) not in {
            "40P01",
            "40001",
        }:
            raise
        raise Conflict() from None


def create_block(*, actor, professional, starts_at, ends_at, reason):
    authorize(actor, professional.pk)
    validate_future(starts_at)
    if ends_at <= starts_at or ends_at > starts_at + timedelta(days=31):
        raise ValidationError("Bloqueio deve durar entre 1 minuto e 31 dias.")
    try:
        with transaction.atomic():
            Professional.objects.select_for_update().get(pk=professional.pk)
            entry = CalendarEntry.objects.create(
                kind="block",
                professional=professional,
                starts_at=starts_at,
                ends_at=ends_at,
                reason=reason,
                created_by=actor.membership if actor else None,
            )
            audit(actor, "block.created", entry)
            return entry
    except (IntegrityError, OperationalError) as exc:
        if isinstance(exc, OperationalError) and getattr(exc.__cause__, "sqlstate", None) not in {
            "40P01",
            "40001",
        }:
            raise
        raise Conflict() from None


def set_hours(*, actor, professional, rows):
    authorize(actor, professional.pk)
    if actor.role != "admin":
        raise PermissionDenied()
    with transaction.atomic():
        Professional.objects.select_for_update().get(pk=professional.pk)
        for a in rows:
            if a["closes_at"] <= a["opens_at"]:
                raise ValidationError("Expediente inválido.")
        for i, a in enumerate(rows):
            if any(
                a["weekday"] == b["weekday"]
                and a["opens_at"] < b["closes_at"]
                and a["closes_at"] > b["opens_at"]
                for b in rows[i + 1 :]
            ):
                raise ValidationError("Expedientes sobrepostos.")
        # Existing bookings are retained; configuration only affects new bookings.
        professional.working_hours.all().delete()
        WorkingHour.objects.bulk_create(
            [WorkingHour(professional=professional, **row) for row in rows]
        )
        audit(actor, "hours.replaced", professional)
