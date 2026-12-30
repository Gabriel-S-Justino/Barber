from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView
from rest_framework.routers import DefaultRouter

from core import views, whatsapp

router = DefaultRouter()
router.register("accounts", views.AccountViewSet, basename="account")
router.register("professionals", views.ProfessionalViewSet, basename="professional")
router.register("services", views.ServiceViewSet, basename="service")
router.register("customers", views.CustomerViewSet, basename="customer")
router.register("appointments", views.EntryViewSet, basename="appointment")
router.register("audit", views.AuditViewSet, basename="audit")
urlpatterns = [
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
