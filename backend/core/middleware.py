class APINoStoreMiddleware:
    """Appointment PII and bearer responses must not enter browser/proxy caches."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        if request.path.startswith("/api/"):
            response["Cache-Control"] = "no-store"
            response["Pragma"] = "no-cache"
        return response


class TenantTransactionMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if not request.path.startswith("/api/"):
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
            return self.get_response(request)
