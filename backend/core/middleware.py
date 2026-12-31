class APINoStoreMiddleware:
    """Appointment PII and bearer responses must not enter browser/proxy caches."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        if request.path.startswith(("/api/", "/admin/")):
            response["Cache-Control"] = "no-store"
            response["Pragma"] = "no-cache"
        return response


class TenantTransactionMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if not request.path.startswith(("/api/", "/admin/")):
            return self.get_response(request)
        from django.conf import settings
        from django.http import JsonResponse

        from .checks import runtime_database_role
        from .tenancy import tenant_scope

        # Tenant is chosen through verified login/token/webhook, never a caller header.
        if request.headers.get("X-Tenant-ID") or request.headers.get("X-Tenant"):
            return JsonResponse({"errors": "Use uma sessão vinculada à barbearia."}, status=400)
        if settings.TENANT_ENFORCE_RUNTIME_SECURITY and runtime_database_role(None):
            return JsonResponse({"errors": "Serviço indisponível."}, status=503)
        with tenant_scope(None):
            if request.path.startswith("/admin/") and request.user.is_authenticated:
                from django.utils import timezone

                from .models import Tenant
                from .platform_auth import platform_authorized
                from .tenancy import activate

                if platform_authorized(request.user):
                    selected = request.session.get("admin_tenant")
                    expires = request.session.get("admin_tenant_expires", 0)
                    if selected and expires > timezone.now().timestamp():
                        tenant = Tenant.objects.filter(pk=selected, active=True).first()
                        if tenant:
                            activate(tenant, platform_actor_id=request.user.pk)
            return self.get_response(request)
