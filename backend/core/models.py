import os
import uuid
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from django.contrib.auth.models import AbstractUser, BaseUserManager
from django.contrib.postgres.constraints import ExclusionConstraint
from django.contrib.postgres.fields import DateTimeRangeField, RangeOperators
from django.core.exceptions import ValidationError
from django.core.validators import MaxValueValidator, MinValueValidator, RegexValidator
from django.db import models, transaction
from django.db.models import F, Func, Q
from django.db.models.functions import Lower
from django.utils.crypto import salted_hmac

from .tenancy import TenantModel, platform_delegated


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, email, password=None, **extra):
        user = self.model(email=email.strip().lower(), **extra)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password, **extra):
        extra.update(is_superuser=True, is_staff=True)
        return self.create_user(email, password, **extra)


class User(AbstractUser):
    auth_version = models.PositiveIntegerField(default=0, editable=False)
    username = None
    email = models.EmailField(unique=True)
    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []
    objects = UserManager()

    class Meta:
        verbose_name = "usuário"
        verbose_name_plural = "usuários"
        constraints = [
            models.UniqueConstraint(Lower("email"), name="unique_lower_email"),
        ]

    def _get_session_auth_hash(self, secret=None):
        # Standard Django primitive; version revokes cookies as well as API sessions.
        return salted_hmac(
            "core.User.get_session_auth_hash",
            f"{self.password}:{self.auth_version}",
            secret=secret,
            algorithm="sha256",
        ).hexdigest()

    def save(self, *args, **kwargs):
        if self.pk is None:
            return super().save(*args, **kwargs)
        with transaction.atomic():
            previous = (
                type(self)
                .objects.select_for_update()
                .filter(pk=self.pk)
                .values("is_active", "is_staff", "is_superuser", "auth_version")
                .first()
            )
            if previous:
                fields = kwargs.get("update_fields")
                security_fields = {"is_active", "is_staff", "is_superuser"}
                if fields is not None:
                    security_fields &= set(fields)
                changed = any(previous[field] != getattr(self, field) for field in security_fields)
                self.auth_version = previous["auth_version"] + int(changed)
                if changed and fields is not None:
                    kwargs["update_fields"] = set(fields) | {"auth_version"}
            return super().save(*args, **kwargs)

    @property
    def platform_role(self):
        return "superadmin" if self.is_superuser and self.is_staff else None

    @property
    def membership(self):
        if platform_delegated(self):
            return None
        from rest_framework.exceptions import AuthenticationFailed

        try:
            return Membership.objects.select_related("user", "tenant").get(user=self, active=True)
        except Membership.DoesNotExist:
            raise AuthenticationFailed("Sessão expirada ou inválida.") from None

    @property
    def role(self):
        return "admin" if platform_delegated(self) else self.membership.role

    @property
    def professional(self):
        member = self.membership
        return member.professional if member else None


def validate_time_zone(value):
    try:
        ZoneInfo(value)
    except (ZoneInfoNotFoundError, ValueError):
        raise ValidationError("Fuso IANA inválido.") from None


class Tenant(models.Model):
    def __str__(self):
        return self.name

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    slug = models.SlugField(unique=True, max_length=63)
    name = models.CharField("Nome", max_length=120)
    time_zone = models.CharField(
        max_length=64, default="America/Sao_Paulo", validators=[validate_time_zone]
    )
    active = models.BooleanField("Ativo", default=True)
    whatsapp_phone_id = models.CharField(
        max_length=40, unique=True, null=True, blank=True, validators=[RegexValidator(r"^\d+$")]
    )
    # References env secrets; no credential values in the database or tenant API.
    whatsapp_secret_prefix = models.CharField(
        max_length=80, blank=True, validators=[RegexValidator(r"^[A-Z][A-Z0-9_]{2,79}$")]
    )

    def whatsapp_config(self):
        prefix = self.whatsapp_secret_prefix
        return {
            key: os.getenv(f"{prefix}_{key}", "") if prefix else ""
            for key in ["APP_SECRET", "VERIFY_TOKEN", "ACCESS_TOKEN"]
        }

    class Meta:
        verbose_name = "barbearia"
        verbose_name_plural = "barbearias"


class Membership(TenantModel):
    def __str__(self):
        return self.name

    class Role(models.TextChoices):
        ADMIN = "admin", "Admin"
        EMPLOYEE = "employee", "Funcionário"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    user = models.ForeignKey(User, on_delete=models.PROTECT, related_name="memberships")
    name = models.CharField("Nome", max_length=80)
    role = models.CharField(max_length=10, choices=Role)
    active = models.BooleanField("Ativo", default=True)

    class Meta:
        verbose_name = "acesso da equipe"
        verbose_name_plural = "acessos da equipe"
        ordering = ["name", "id"]
        constraints = [
            models.UniqueConstraint(fields=["tenant", "user"], name="unique_tenant_member"),
            models.CheckConstraint(
                condition=Q(role__in=["admin", "employee"]), name="valid_member_role"
            ),
        ]


class Invitation(TenantModel):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    digest = models.CharField(max_length=64, unique=True)
    email = models.EmailField()
    name = models.CharField("Nome", max_length=80)
    role = models.CharField(max_length=10, choices=Membership.Role)
    expires_at = models.DateTimeField()
    accepted_at = models.DateTimeField(null=True)
    created_at = models.DateTimeField(auto_now_add=True)


class AccessToken(models.Model):
    digest = models.CharField(max_length=64, primary_key=True)
    user = models.ForeignKey(User, on_delete=models.CASCADE)
    tenant = models.ForeignKey(Tenant, on_delete=models.CASCADE)
    membership = models.ForeignKey(Membership, on_delete=models.CASCADE)
    session_hash = models.CharField(max_length=64)
    expires_at = models.DateTimeField(db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)


class LoginWindow(models.Model):
    """Opaque account/IP buckets. Locked in DB to make login limits atomic."""

    key = models.CharField(max_length=64, primary_key=True)
    started_at = models.DateTimeField()
    attempts = models.PositiveIntegerField(default=0)


class Service(TenantModel):
    def __str__(self):
        return self.name

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    name = models.CharField("Nome", max_length=80)
    duration_minutes = models.PositiveSmallIntegerField(
        "Duração (min)", validators=[MinValueValidator(15), MaxValueValidator(480)]
    )
    price = models.DecimalField(
        "Preço", max_digits=9, decimal_places=2, validators=[MinValueValidator(0)]
    )
    active = models.BooleanField("Ativo", default=True)

    class Meta:
        verbose_name = "serviço"
        verbose_name_plural = "serviços"
        ordering = ["name", "id"]
        constraints = [
            models.CheckConstraint(condition=Q(price__gte=0), name="nonnegative_service_price"),
            models.CheckConstraint(
                condition=Q(duration_minutes__gte=15, duration_minutes__lte=480),
                name="valid_service_duration",
            ),
        ]


class Professional(TenantModel):
    def __str__(self):
        return self.name

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    membership = models.OneToOneField(
        Membership, on_delete=models.PROTECT, related_name="professional"
    )
    name = models.CharField("Nome", max_length=80)
    specialty = models.CharField("Especialidade", max_length=120, blank=True)
    active = models.BooleanField("Ativo", default=True)
    services = models.ManyToManyField(
        Service, through="ProfessionalService", related_name="professionals", blank=True
    )

    @property
    def user(self):
        return self.membership.user

    class Meta:
        verbose_name = "profissional"
        verbose_name_plural = "profissionais"
        ordering = ["name", "id"]


phone_validator = RegexValidator(
    r"^\+[1-9]\d{7,14}$", "Use o formato E.164, por exemplo +5511999999999."
)


class Customer(TenantModel):
    def __str__(self):
        return self.name

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    name = models.CharField("Nome", max_length=80)
    phone = models.CharField(max_length=16, validators=[phone_validator])
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "cliente"
        verbose_name_plural = "clientes"
        constraints = [
            models.UniqueConstraint(fields=["tenant", "phone"], name="unique_tenant_customer_phone")
        ]
        ordering = ["name", "id"]


class ProfessionalService(TenantModel):
    professional = models.ForeignKey(Professional, on_delete=models.CASCADE)
    service = models.ForeignKey(Service, on_delete=models.CASCADE)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["professional", "service"], name="unique_professional_service"
            )
        ]


class WorkingHour(TenantModel):
    professional = models.ForeignKey(
        Professional, on_delete=models.CASCADE, related_name="working_hours"
    )
    weekday = models.PositiveSmallIntegerField(validators=[MaxValueValidator(6)])  # Monday = 0
    opens_at = models.TimeField()
    closes_at = models.TimeField()

    class Meta:
        verbose_name = "expediente"
        verbose_name_plural = "expedientes"
        ordering = ["weekday", "opens_at", "id"]
        constraints = [
            models.CheckConstraint(condition=Q(weekday__lte=6), name="valid_weekday"),
            models.CheckConstraint(
                condition=Q(closes_at__gt=F("opens_at")), name="valid_working_hours"
            ),
            models.UniqueConstraint(
                fields=["professional", "weekday", "opens_at"], name="unique_working_start"
            ),
        ]


class CalendarEntry(TenantModel):
    """Bookings and blocks share one exclusion constraint: no cross-table races."""

    class Kind(models.TextChoices):
        BOOKING = "booking", "Agendamento"
        BLOCK = "block", "Bloqueio"

    class Status(models.TextChoices):
        CONFIRMED = "confirmed", "Confirmado"
        CANCELLED = "cancelled", "Cancelado"
        COMPLETED = "completed", "Concluído"
        NO_SHOW = "no_show", "Não compareceu"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    professional = models.ForeignKey(Professional, on_delete=models.PROTECT, related_name="entries")
    customer = models.ForeignKey(Customer, on_delete=models.PROTECT, null=True, blank=True)
    service = models.ForeignKey(Service, on_delete=models.PROTECT, null=True, blank=True)
    kind = models.CharField(max_length=10, choices=Kind, default=Kind.BOOKING)
    status = models.CharField(max_length=12, choices=Status, default=Status.CONFIRMED)
    starts_at = models.DateTimeField("Início")
    ends_at = models.DateTimeField("Fim")
    price = models.DecimalField("Preço", max_digits=9, decimal_places=2, default=0)
    duration_minutes = models.PositiveSmallIntegerField("Duração (min)", default=0)
    service_name = models.CharField("Nome", max_length=80, blank=True)
    reason = models.CharField(max_length=200, blank=True)
    source = models.CharField(
        max_length=12,
        default="internal",
        choices=[("internal", "Interno"), ("whatsapp", "WhatsApp")],
    )
    created_by = models.ForeignKey(
        Membership, on_delete=models.SET_NULL, null=True, related_name="+"
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "agendamento ou bloqueio"
        verbose_name_plural = "agenda"
        ordering = ["starts_at", "id"]
        indexes = [
            models.Index(fields=["tenant", "professional", "starts_at"]),
            models.Index(fields=["tenant", "starts_at", "status"]),
        ]
        constraints = [
            models.CheckConstraint(
                condition=Q(ends_at__gt=F("starts_at")), name="positive_calendar_interval"
            ),
            models.CheckConstraint(condition=Q(price__gte=0), name="nonnegative_booking_price"),
            models.CheckConstraint(
                condition=Q(status__in=["confirmed", "cancelled", "completed", "no_show"]),
                name="valid_entry_status",
            ),
            models.CheckConstraint(
                condition=Q(source__in=["internal", "whatsapp"]), name="valid_entry_source"
            ),
            models.CheckConstraint(
                condition=(
                    Q(
                        kind="booking",
                        customer__isnull=False,
                        service__isnull=False,
                        duration_minutes__gte=15,
                    )
                    | Q(kind="block", customer__isnull=True, service__isnull=True)
                ),
                name="valid_calendar_kind",
            ),
            ExclusionConstraint(
                name="no_professional_overlap",
                expressions=[
                    ("tenant", RangeOperators.EQUAL),
                    ("professional", RangeOperators.EQUAL),
                    (
                        Func(
                            "starts_at",
                            "ends_at",
                            models.Value("[)"),
                            function="TSTZRANGE",
                            output_field=DateTimeRangeField(),
                        ),
                        RangeOperators.OVERLAPS,
                    ),
                ],
                condition=~Q(status="cancelled"),
            ),
        ]


class IdempotencyRecord(TenantModel):
    scope = models.CharField(max_length=80)
    key = models.UUIDField()
    fingerprint = models.CharField(max_length=64)
    entry = models.ForeignKey(CalendarEntry, on_delete=models.PROTECT)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["tenant", "scope", "key"], name="unique_idempotency_scope"
            )
        ]


class AuditEvent(TenantModel):
    actor = models.ForeignKey(Membership, on_delete=models.SET_NULL, null=True)
    action = models.CharField(max_length=40)
    object_id = models.CharField(max_length=80)
    changes = models.JSONField(default=dict)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        verbose_name = "evento da unidade"
        verbose_name_plural = "auditoria da unidade"
        ordering = ["-created_at", "-id"]


class Conversation(TenantModel):
    phone = models.CharField(max_length=16, validators=[phone_validator])
    state = models.CharField(max_length=20, default="service")
    data = models.JSONField(default=dict)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["tenant", "phone"], name="unique_tenant_conversation")
        ]


class IncomingMessage(TenantModel):
    message_id = models.CharField(max_length=255)
    received_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["tenant", "message_id"], name="unique_tenant_message")
        ]


class Outbox(TenantModel):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    # Business key prevents enqueueing the same notification twice.
    dedup_key = models.CharField(max_length=300)
    recipient = models.CharField(max_length=16)
    text = models.TextField()
    attempts = models.PositiveSmallIntegerField(default=0)
    next_attempt_at = models.DateTimeField(db_index=True)
    sent_at = models.DateTimeField(null=True)
    failed_at = models.DateTimeField(null=True)
    provider_message_id = models.CharField(max_length=255, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["tenant", "dedup_key"], name="unique_tenant_outbox")
        ]


class PlatformSession(models.Model):
    """Separate credential for the control plane; never valid on tenant endpoints."""

    digest = models.CharField(max_length=64, primary_key=True)
    user = models.ForeignKey(User, on_delete=models.CASCADE)
    session_hash = models.CharField(max_length=64)
    expires_at = models.DateTimeField(db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)


class PlatformTenantAccess(models.Model):
    """Explicit, short-lived access to exactly one tenant, bound to a live platform session."""

    digest = models.CharField(max_length=64, primary_key=True)
    session = models.ForeignKey(PlatformSession, on_delete=models.CASCADE)
    tenant = models.ForeignKey(Tenant, on_delete=models.PROTECT)
    expires_at = models.DateTimeField(db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)


class PlatformAuditEvent(models.Model):
    actor = models.ForeignKey(User, on_delete=models.PROTECT)
    tenant = models.ForeignKey(Tenant, on_delete=models.PROTECT, null=True)
    action = models.CharField(max_length=80)
    object_id = models.CharField(max_length=80)
    changes = models.JSONField(default=dict)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        verbose_name = "evento global"
        verbose_name_plural = "auditoria global"
        ordering = ["-created_at", "-id"]
