"""Platform authentication is separate from tenant membership authentication."""

import secrets

from django.conf import settings
from django.db import transaction
from django.utils import timezone
from django.utils.crypto import constant_time_compare
from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import AuthenticationFailed
from rest_framework.permissions import BasePermission

from .auth import digest
from .models import PlatformSession, PlatformTenantAccess
from .tenancy import activate


def platform_authorized(user):
    return bool(user.is_authenticated and user.is_active and user.is_superuser and user.is_staff)


def session_valid(session):
    return (
        session.expires_at > timezone.now()
        and platform_authorized(session.user)
        and constant_time_compare(session.session_hash, session.user.get_session_auth_hash())
    )


def bearer_value(header, prefix):
    parts = header.split()
    if len(parts) != 2 or parts[0].lower() != b"bearer" or len(parts[1]) > 128:
        raise AuthenticationFailed("Credenciais inválidas.")
    try:
        value = parts[1].decode("ascii")
    except UnicodeDecodeError:
        raise AuthenticationFailed("Credenciais inválidas.") from None
    if not value.startswith(prefix):
        raise AuthenticationFailed("Tipo de sessão inválido.")
    return value


class PlatformAuthentication(BaseAuthentication):
    def authenticate(self, request):
        header = get_authorization_header(request)
        if not header:
            return None
        raw = bearer_value(header, "platform_")
        session = PlatformSession.objects.select_related("user").filter(digest=digest(raw)).first()
        if not session or not session_valid(session):
            raise AuthenticationFailed("Sessão de plataforma inválida ou expirada.")
        return session.user, session

    def authenticate_header(self, request):
        return "Bearer"


class SuperadminOnly(BasePermission):
    def has_permission(self, request, view):
        return isinstance(request.auth, PlatformSession) and platform_authorized(request.user)


class PlatformBearerScheme(OpenApiAuthenticationExtension):
    target_class = "core.platform_auth.PlatformAuthentication"
    name = "platformBearerAuth"

    def get_security_definition(self, auto_schema):
        return {"type": "http", "scheme": "bearer", "bearerFormat": "opaque-platform"}


def issue_platform_session(user):
    # All session issuers serialize on this user's row.
    with transaction.atomic():
        raw = "platform_" + secrets.token_urlsafe(48)
        expires = timezone.now() + settings.PLATFORM_TOKEN_TTL
        PlatformSession.objects.filter(user=user, expires_at__lte=timezone.now()).delete()
        stale = list(
            PlatformSession.objects.filter(user=user)
            .order_by("-created_at")
            .values_list("digest", flat=True)[2:]
        )
        PlatformSession.objects.filter(digest__in=stale).delete()
        PlatformSession.objects.create(
            digest=digest(raw),
            user=user,
            expires_at=expires,
            session_hash=user.get_session_auth_hash(),
        )
    return raw, expires


def authenticate_tenant_access(header):
    raw = bearer_value(header, "support_")
    grant = (
        PlatformTenantAccess.objects.select_related("session__user", "tenant")
        .filter(digest=digest(raw))
        .first()
    )
    if (
        not grant
        or grant.expires_at <= timezone.now()
        or not grant.tenant.active
        or not session_valid(grant.session)
    ):
        raise AuthenticationFailed("Acesso de plataforma inválido ou expirado.")
    user = grant.session.user
    activate(grant.tenant, platform_actor_id=user.pk)
    return user, grant
