from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView
from rest_framework.routers import APIRootView, DefaultRouter

from core import platform_views, views, whatsapp
from core.admin import site
from core.platform_auth import PlatformAuthentication, SuperadminOnly

router = DefaultRouter()
router.register("accounts", views.AccountViewSet, basename="account")
router.register("professionals", views.ProfessionalViewSet, basename="professional")
router.register("services", views.ServiceViewSet, basename="service")
router.register("customers", views.CustomerViewSet, basename="customer")
router.register("appointments", views.EntryViewSet, basename="appointment")
router.register("audit", views.AuditViewSet, basename="audit")
platform_router = DefaultRouter()
platform_router.register(
    "tenants", platform_views.PlatformTenantViewSet, basename="platform-tenant"
)
platform_router.register("users", platform_views.PlatformUserViewSet, basename="platform-user")
platform_router.register("audit", platform_views.PlatformAuditViewSet, basename="platform-audit")


class PlatformAPIRootView(APIRootView):
    authentication_classes = [PlatformAuthentication]
    permission_classes = [SuperadminOnly]


platform_router.APIRootView = PlatformAPIRootView
urlpatterns = [
    path("admin/", site.urls),
    path("api/v1/platform/auth/login/", platform_views.PlatformLoginView.as_view()),
    path("api/v1/platform/auth/me/", platform_views.PlatformMeView.as_view()),
    path("api/v1/platform/auth/logout/", platform_views.PlatformLogoutView.as_view()),
    path("api/v1/platform/auth/password/", platform_views.PlatformPasswordView.as_view()),
    path(
        "api/v1/platform/schema/",
        SpectacularAPIView.as_view(
            authentication_classes=[PlatformAuthentication], permission_classes=[SuperadminOnly]
        ),
        name="platform-schema",
    ),
    path("api/v1/platform/", include(platform_router.urls)),
    path("health/", views.health),
    path("api/v1/auth/accept-invitation/", views.AcceptInvitationView.as_view()),
    path("api/v1/invitations/", views.InvitationView.as_view()),
    path("api/v1/business/", views.BusinessView.as_view()),
    path("api/v1/auth/login/", views.LoginView.as_view()),
    path("api/v1/auth/me/", views.MeView.as_view()),
    path("api/v1/auth/logout/", views.LogoutView.as_view()),
    path("api/v1/auth/password/", views.PasswordView.as_view()),
    path("api/v1/reports/summary/", views.SummaryView.as_view()),
    path("api/v1/availability/", views.AvailabilityView.as_view()),
    path("api/v1/", include(router.urls)),
    path(
        "api/v1/schema/",
        SpectacularAPIView.as_view(permission_classes=[views.AdminOnly]),
        name="schema",
    ),
    path("api/v1/webhooks/whatsapp/<slug:tenant_slug>/", whatsapp.webhook),
]
