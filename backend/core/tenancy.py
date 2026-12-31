"""Request/task-local scope. Never derive this context from an arbitrary HTTP header."""

from contextlib import contextmanager
from contextvars import ContextVar
from zoneinfo import ZoneInfo

from django.db import connection, models, transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied

_current = ContextVar("barber_tenant", default=None)
_platform_actor = ContextVar("platform_actor", default=None)


def current_tenant():
    tenant = _current.get()
    if tenant is None:
        raise PermissionDenied("Contexto de barbearia ausente.")
    return tenant


def current_tenant_id():
    tenant = _current.get()
    return tenant.pk if tenant else None


def platform_delegated(user):
    return bool(
        _current.get() is not None
        and _platform_actor.get() == user.pk
        and user.is_active
        and user.is_superuser
        and user.is_staff
    )


def activate(tenant, *, platform_actor_id=None):
    _current.set(tenant)
    _platform_actor.set(platform_actor_id if tenant else None)
    timezone.activate(ZoneInfo(tenant.time_zone) if tenant else timezone.get_default_timezone())
    if connection.in_atomic_block and not connection.needs_rollback:
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT set_config('app.tenant_id', %s, true)", [str(tenant.pk) if tenant else ""]
            )


@contextmanager
def tenant_scope(tenant):
    previous = _current.get()
    previous_actor = _platform_actor.get()
    try:
        with transaction.atomic():
            activate(tenant)
            yield tenant
    finally:
        activate(previous, platform_actor_id=previous_actor)


class TenantManager(models.Manager):
    def get_queryset(self):
        return super().get_queryset().filter(tenant_id=current_tenant().pk)


class TenantModel(models.Model):
    tenant = models.ForeignKey("core.Tenant", on_delete=models.PROTECT, default=current_tenant_id)
    objects = TenantManager()
    # Explicit administrative escape hatch; never used by an HTTP handler.
    unscoped = models.Manager()

    class Meta:
        abstract = True

    def save(self, *args, **kwargs):
        if self.tenant_id != current_tenant().pk:
            raise PermissionDenied("Objeto de outra barbearia.")
        return super().save(*args, **kwargs)
