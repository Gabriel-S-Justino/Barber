import hashlib
import secrets
from datetime import timedelta

from django.conf import settings
from django.db import transaction
from django.utils import timezone
from django.utils.crypto import constant_time_compare
from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import AuthenticationFailed

from .models import AccessToken, LoginWindow, Membership
from .tenancy import activate, current_tenant


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


class BearerAuthentication(BaseAuthentication):
    def authenticate(self, request):
        header = get_authorization_header(request)
        if header.lower().startswith(b"bearer support_"):
            from .platform_auth import authenticate_tenant_access

            return authenticate_tenant_access(header)
        parts = header.split()
        if not parts:
            return None
        if len(parts) != 2 or parts[0].lower() != b"bearer" or len(parts[1]) > 128:
            raise AuthenticationFailed("Credenciais inválidas.")
        try:
            token = AccessToken.objects.select_related("user", "tenant").get(
                digest=digest(parts[1].decode("ascii"))
            )
        except (AccessToken.DoesNotExist, UnicodeDecodeError):
            raise AuthenticationFailed("Credenciais inválidas.") from None
        if (
            token.expires_at <= timezone.now()
            or not token.user.is_active
            or not token.tenant.active
            or not constant_time_compare(token.session_hash, token.user.get_session_auth_hash())
        ):
            raise AuthenticationFailed("Sessão expirada ou inválida.")
        activate(token.tenant)
        if not Membership.objects.filter(
            pk=token.membership_id, user=token.user, active=True
        ).exists():
            raise AuthenticationFailed("Sessão expirada ou inválida.")
        return token.user, token

    def authenticate_header(self, request):
        return "Bearer"


class BearerScheme(OpenApiAuthenticationExtension):
    target_class = "core.auth.BearerAuthentication"
    name = "bearerAuth"

    def get_security_definition(self, auto_schema):
        return {"type": "http", "scheme": "bearer", "bearerFormat": "opaque"}


def issue_token(user):
    membership = user.membership
    raw = secrets.token_urlsafe(48)
    expires = timezone.now() + settings.API_TOKEN_TTL
    AccessToken.objects.filter(membership=membership, expires_at__lte=timezone.now()).delete()
    # Limit concurrent sessions. Call while holding the user row lock.
    old = list(
        AccessToken.objects.filter(membership=membership)
        .order_by("-created_at")
        .values_list("digest", flat=True)[4:]
    )
    AccessToken.objects.filter(digest__in=old).delete()
    AccessToken.objects.create(
        digest=digest(raw),
        user=user,
        tenant=current_tenant(),
        membership=membership,
        expires_at=expires,
        session_hash=user.get_session_auth_hash(),
    )
    return raw, expires


def allow_login(email, ip):
    """Counters commit even on rejected logins. Uniform for existing/unknown emails."""
    now = timezone.now()
    allowed = True
    with transaction.atomic():
        buckets = sorted([(digest("account:" + email), 10), (digest("ip:" + ip), 50)])
        for key, limit in buckets:
            LoginWindow.objects.get_or_create(key=key, defaults={"started_at": now})
            window = LoginWindow.objects.select_for_update().get(key=key)
            if now - window.started_at >= timedelta(minutes=10):
                window.started_at = now
                window.attempts = 0
            window.attempts = min(window.attempts + 1, limit + 1)
            allowed = allowed and window.attempts <= limit
            window.save(update_fields=["started_at", "attempts"])
    return allowed
