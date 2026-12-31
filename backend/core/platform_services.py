"""Shared privileged operations for REST and Django Admin."""

from django.db import transaction
from rest_framework.exceptions import PermissionDenied, ValidationError

from .models import (
    AccessToken,
    PlatformAuditEvent,
    PlatformSession,
    PlatformTenantAccess,
    Tenant,
    User,
)
from .platform_auth import platform_authorized
from .scheduling import advisory_lock


def platform_audit(actor, action, obj, *, tenant=None, **changes):
    PlatformAuditEvent.objects.create(
        actor=actor, tenant=tenant, action=action, object_id=str(obj.pk), changes=changes
    )


def require_actor(actor):
    if not platform_authorized(User.objects.get(pk=actor.pk)):
        raise PermissionDenied()


def set_tenant_active(actor, tenant_id, active):
    with transaction.atomic():
        require_actor(actor)
        tenant = Tenant.objects.select_for_update().get(pk=tenant_id)
        before = tenant.active
        tenant.active = active
        tenant.save(update_fields=["active"])
        if not active:
            AccessToken.objects.filter(tenant=tenant).delete()
            PlatformTenantAccess.objects.filter(tenant=tenant).delete()
        platform_audit(
            actor,
            "tenant.activated" if active else "tenant.suspended",
            tenant,
            tenant=tenant,
            before=before,
            after=active,
        )
    return tenant


def set_user_active(actor, user_id, active):
    with transaction.atomic():
        advisory_lock("platform-user-administration")
        require_actor(actor)
        user = User.objects.select_for_update().get(pk=user_id)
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
    return user
