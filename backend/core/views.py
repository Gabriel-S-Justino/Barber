import secrets
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from django.contrib.auth import authenticate, password_validation
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.http import JsonResponse
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import mixins, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import (
    AuthenticationFailed,
    PermissionDenied,
    Throttled,
    ValidationError,
)
from rest_framework.permissions import AllowAny, BasePermission
from rest_framework.response import Response
from rest_framework.views import APIView

from . import serializers as s
from .auth import allow_login, digest, issue_token
from .models import (
    AccessToken,
    AuditEvent,
    CalendarEntry,
    Customer,
    Invitation,
    Membership,
    PlatformSession,
    Professional,
    Service,
    Tenant,
    User,
)
from .scheduling import (
    advisory_lock,
    audit,
    authorize,
    availability,
    create_block,
    create_booking,
    local,
    set_hours,
    transition,
)
from .tenancy import activate, current_tenant, platform_delegated


class AdminOnly(BasePermission):
    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated and request.user.role == "admin")


class CataloguePermission(BasePermission):
    def has_permission(self, request, view):
        return bool(
            request.user
            and request.user.is_authenticated
            and (request.method in ["GET", "HEAD", "OPTIONS"] or request.user.role == "admin")
        )


def valid(serializer, data, **kwargs):
    item = serializer(data=data, **kwargs)
    item.is_valid(raise_exception=True)
    return item.validated_data


def professionals_for(user):
    qs = Professional.objects.all()
    return (
        qs
        if user.role == "admin"
        else qs.filter(membership__user=user, membership__active=True, active=True)
    )


class LoginView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get_authenticate_header(self, request):
        return "Bearer"

    @extend_schema(request=s.LoginSerializer, responses=s.TokenSerializer)
    def post(self, request):
        data = valid(s.LoginSerializer, request.data)
        email = data["email"].strip().lower()
        tenant = Tenant.objects.filter(slug=data["tenant"], active=True).first()
        if not allow_login(email, request.META.get("REMOTE_ADDR", "unknown")):
            raise Throttled(wait=600, detail="Muitas tentativas. Tente mais tarde.")
        user = authenticate(request=request, email=email, password=data["password"])
        if user is None or tenant is None:
            raise AuthenticationFailed("Email ou senha inválidos.")
        activate(tenant)
        if not Membership.objects.filter(user=user, active=True).exists():
            raise AuthenticationFailed("Email ou senha inválidos.")
        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=user.pk)
            if not user.is_active or not user.check_password(data["password"]):
                raise AuthenticationFailed("Email ou senha inválidos.")
            token, expires = issue_token(user)
            audit(user, "auth.login", user)
        response = Response(
            {"token": token, "expires_at": expires, "user": s.UserSerializer(user).data}
        )
        response["Cache-Control"] = "no-store"
        return response


class MeView(APIView):
    @extend_schema(responses=s.UserSerializer)
    def get(self, request):
        response = Response(s.UserSerializer(request.user).data)
        response["Cache-Control"] = "no-store"
        return response


class LogoutView(APIView):
    @extend_schema(request=None, responses={204: None})
    def post(self, request):
        request.auth.delete()
        return Response(status=204)


class PasswordView(APIView):
    @extend_schema(request=s.PasswordSerializer, responses={204: None})
    def post(self, request):
        data = valid(s.PasswordSerializer, request.data)
        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=request.user.pk)
            if not user.check_password(data["current_password"]):
                raise ValidationError("Senha atual inválida.")
            try:
                password_validation.validate_password(data["new_password"], user)
            except DjangoValidationError as exc:
                raise ValidationError({"new_password": exc.messages}) from None
            user.set_password(data["new_password"])
            user.save(update_fields=["password"])
            AccessToken.objects.filter(user=user).delete()
            PlatformSession.objects.filter(user=user).delete()
            audit(user, "auth.password_changed", user)
        return Response(status=204)


class AccountViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    permission_classes = [AdminOnly]
    serializer_class = s.MembershipSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return Membership.unscoped.none()
        return Membership.objects.select_related("user", "professional")

    @extend_schema(request=None, responses={204: None})
    @action(detail=True, methods=["post"])
    def deactivate(self, request, pk=None):
        with transaction.atomic():
            advisory_lock(f"account-administration:{current_tenant().pk}")
            if (
                not platform_delegated(request.user)
                and not Membership.objects.filter(
                    user=request.user, active=True, role="admin"
                ).exists()
            ):
                raise PermissionDenied()
            member = Membership.objects.select_for_update().get(pk=self.get_object().pk)
            if member.user_id == request.user.pk:
                raise ValidationError("Não é permitido desativar o próprio vínculo.")
            member.active = False
            member.save(update_fields=["active"])
            AccessToken.objects.filter(membership=member).delete()
            audit(request.user, "membership.deactivated", member)
        return Response(status=204)


class InvitationView(APIView):
    permission_classes = [AdminOnly]

    @extend_schema(
        request=s.InvitationCreateSerializer, responses={201: s.InvitationResultSerializer}
    )
    def post(self, request):
        data = valid(s.InvitationCreateSerializer, request.data)
        email = data["email"].strip().lower()
        with transaction.atomic():
            advisory_lock(f"invite:{current_tenant().pk}:{email}")
            if Membership.objects.filter(user__email=email, active=True).exists():
                raise ValidationError("Já existe um vínculo ativo nesta barbearia.")
            Invitation.objects.filter(email=email, accepted_at__isnull=True).update(
                expires_at=timezone.now()
            )
            raw = secrets.token_urlsafe(48)
            invite = Invitation.objects.create(
                email=email,
                name=data["name"],
                role=data["role"],
                digest=digest(raw),
                expires_at=timezone.now() + timedelta(hours=24),
            )
            audit(request.user, "invitation.created", invite, role=invite.role)
        return Response({"invite_token": raw, "expires_at": invite.expires_at}, status=201)


class AcceptInvitationView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get_authenticate_header(self, request):
        return "Bearer"

    @extend_schema(request=s.InvitationAcceptSerializer, responses=s.TokenSerializer)
    def post(self, request):
        data = valid(s.InvitationAcceptSerializer, request.data)
        email = data["email"].strip().lower()
        if not allow_login(email, request.META.get("REMOTE_ADDR", "unknown")):
            raise Throttled(wait=600)
        tenant = Tenant.objects.filter(slug=data["tenant"], active=True).first()
        if not tenant:
            raise AuthenticationFailed("Convite ou credenciais inválidos.")
        activate(tenant)
        with transaction.atomic():
            invite = (
                Invitation.objects.select_for_update()
                .filter(
                    digest=digest(data["invite_token"]),
                    email=email,
                    accepted_at__isnull=True,
                    expires_at__gt=timezone.now(),
                )
                .first()
            )
            if not invite:
                raise AuthenticationFailed("Convite ou credenciais inválidos.")
            # Serialize creation of global identity across tenants; never reset another tenant's password.
            advisory_lock(f"identity:{email}")
            user = User.objects.select_for_update().filter(email=email).first()
            if user:
                if not user.is_active or not user.check_password(data["password"]):
                    raise AuthenticationFailed("Convite ou credenciais inválidos.")
            else:
                user = User(email=email)
                try:
                    password_validation.validate_password(data["password"], user)
                except DjangoValidationError as exc:
                    raise ValidationError({"password": exc.messages}) from None
                user.set_password(data["password"])
                user.save()
            member, created = Membership.objects.get_or_create(
                user=user, defaults={"name": invite.name, "role": invite.role}
            )
            if not created and member.active:
                raise ValidationError("Convite ou credenciais inválidos.")
            member.name, member.role, member.active = invite.name, invite.role, True
            member.save()
            if member.role == "employee":
                Professional.objects.get_or_create(
                    membership=member, defaults={"name": member.name}
                )
            invite.accepted_at = timezone.now()
            invite.save(update_fields=["accepted_at"])
            audit(user, "invitation.accepted", member)
            token, expires = issue_token(user)
        return Response(
            {"token": token, "expires_at": expires, "user": s.UserSerializer(user).data}
        )


class BusinessView(APIView):
    @extend_schema(responses=s.TenantSerializer)
    def get(self, request):
        return Response(s.TenantSerializer(current_tenant()).data)

    @extend_schema(request=s.TenantSerializer, responses=s.TenantSerializer)
    def patch(self, request):
        if request.user.role != "admin":
            raise PermissionDenied()
        serializer = s.TenantSerializer(current_tenant(), data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        tenant = serializer.save()
        audit(request.user, "tenant.updated", tenant, fields=list(serializer.validated_data))
        return Response(serializer.data)


class ServiceViewSet(
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.CreateModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    def get_queryset(self):
        return (
            Service.unscoped.none()
            if getattr(self, "swagger_fake_view", False)
            else Service.objects.all()
        )

    serializer_class = s.ServiceSerializer
    permission_classes = [CataloguePermission]
    http_method_names = ["get", "post", "patch", "head", "options"]

    def perform_create(self, serializer):
        with transaction.atomic():
            obj = serializer.save()
            audit(self.request.user, "service.created", obj)

    def perform_update(self, serializer):
        with transaction.atomic():
            Service.objects.select_for_update().get(pk=serializer.instance.pk)
            obj = serializer.save()
            audit(self.request.user, "service.updated", obj)


class ProfessionalViewSet(
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    serializer_class = s.ProfessionalSerializer
    permission_classes = [CataloguePermission]
    http_method_names = ["get", "post", "patch", "put", "head", "options"]

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return Professional.unscoped.none()
        return (
            professionals_for(self.request.user)
            .select_related("membership__user")
            .prefetch_related("services", "working_hours")
        )

    def perform_update(self, serializer):
        with transaction.atomic():
            Professional.objects.select_for_update().get(pk=serializer.instance.pk)
            obj = serializer.save()
            audit(self.request.user, "professional.updated", obj)

    @extend_schema(request=s.HoursRequestSerializer, responses=s.ProfessionalSerializer)
    @action(detail=True, methods=["put"], permission_classes=[AdminOnly])
    def hours(self, request, pk=None):
        professional = self.get_object()
        data = valid(s.HoursRequestSerializer, request.data)
        set_hours(actor=request.user, professional=professional, rows=data["hours"])
        return Response(self.get_serializer(self.get_object()).data)


class CustomerViewSet(
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    def get_queryset(self):
        return (
            Customer.unscoped.none()
            if getattr(self, "swagger_fake_view", False)
            else Customer.objects.all()
        )

    serializer_class = s.CustomerSerializer
    permission_classes = [AdminOnly]
    http_method_names = ["get", "patch", "head", "options"]

    def perform_update(self, serializer):
        with transaction.atomic():
            obj = serializer.save()
            audit(self.request.user, "customer.updated", obj)


class EntryViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    serializer_class = s.EntrySerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return CalendarEntry.unscoped.none()
        qs = CalendarEntry.objects.filter(
            professional__in=professionals_for(self.request.user)
        ).select_related("customer", "professional", "service")
        if self.action != "list":
            return qs
        data = valid(s.EntryQuerySerializer, self.request.query_params)
        day = local(timezone.now()).date()
        begin, end = data.get("start_date", day), data.get("end_date", data.get("start_date", day))
        if end < begin or (end - begin).days > 31:
            raise ValidationError("Consulte até 31 dias por requisição.")
        zone = ZoneInfo(current_tenant().time_zone)
        qs = qs.filter(
            starts_at__lt=datetime.combine(end + timedelta(days=1), datetime.min.time(), zone),
            ends_at__gt=datetime.combine(begin, datetime.min.time(), zone),
        )
        if data.get("professional"):
            authorize(self.request.user, data["professional"])
            qs = qs.filter(professional=data["professional"])
        return qs

    @extend_schema(
        request=s.BookingCreateSerializer,
        responses={201: s.EntrySerializer, 200: s.EntrySerializer},
    )
    def create(self, request):
        data = valid(s.BookingCreateSerializer, request.data)
        authorize(request.user, data["professional"].pk)
        with transaction.atomic():
            request_name = data.pop("customer_name")
            customer, _ = Customer.objects.get_or_create(
                phone=data.pop("customer_phone"), defaults={"name": request_name}
            )
            entry, created = create_booking(
                actor=request.user,
                customer=customer,
                request_name=request_name,
                key=data.pop("idempotency_key"),
                **data,
            )
        return Response(self.get_serializer(entry).data, status=201 if created else 200)

    @extend_schema(request=s.TransferSerializer, responses=s.EntrySerializer)
    @action(detail=True, methods=["post"], permission_classes=[AdminOnly])
    def transfer(self, request, pk=None):
        data = valid(s.TransferSerializer, request.data)
        entry = transition(
            actor=request.user, entry_id=self.get_object().pk, destination=data["professional"]
        )
        return Response(self.get_serializer(entry).data)

    @extend_schema(request=s.StatusSerializer, responses=s.EntrySerializer)
    @action(detail=True, methods=["post"], url_path="status")
    def change_status(self, request, pk=None):
        data = valid(s.StatusSerializer, request.data)
        entry = transition(actor=request.user, entry_id=self.get_object().pk, status=data["status"])
        return Response(self.get_serializer(entry).data)

    @extend_schema(request=s.BlockCreateSerializer, responses={201: s.EntrySerializer})
    @action(detail=False, methods=["post"])
    def blocks(self, request):
        data = valid(s.BlockCreateSerializer, request.data)
        entry = create_block(actor=request.user, **data)
        return Response(self.get_serializer(entry).data, status=201)


class AvailabilityView(APIView):
    @extend_schema(
        parameters=[s.AvailabilityQuerySerializer],
        responses={
            200: {
                "type": "object",
                "properties": {"slots": {"type": "array", "items": {"type": "object"}}},
            }
        },
    )
    def get(self, request):
        data = valid(s.AvailabilityQuerySerializer, request.query_params)
        professionals = professionals_for(request.user).filter(
            active=True, membership__active=True, membership__user__is_active=True
        )
        if data.get("professional"):
            authorize(request.user, data["professional"].pk)
            professionals = professionals.filter(pk=data["professional"].pk)
        return Response(
            {
                "timezone": current_tenant().time_zone,
                "slots": availability(data["date"], data["service"], professionals),
            }
        )


class AuditViewSet(mixins.ListModelMixin, viewsets.GenericViewSet):
    def get_queryset(self):
        return (
            AuditEvent.unscoped.none()
            if getattr(self, "swagger_fake_view", False)
            else AuditEvent.objects.all()
        )

    serializer_class = s.AuditSerializer
    permission_classes = [AdminOnly]


def health(request):
    return JsonResponse({"status": "ok"})


class SummaryView(APIView):
    permission_classes = [AdminOnly]

    @extend_schema(parameters=[s.EntryQuerySerializer], responses={200: {"type": "object"}})
    def get(self, request):
        from django.db.models import Count, Q, Sum

        data = valid(s.EntryQuerySerializer, request.query_params)
        today = local(timezone.now()).date()
        start, end = (
            data.get("start_date", today),
            data.get("end_date", data.get("start_date", today)),
        )
        if end < start or (end - start).days > 31:
            raise ValidationError("Consulte até 31 dias por requisição.")
        zone = ZoneInfo(current_tenant().time_zone)
        qs = CalendarEntry.objects.filter(
            kind="booking",
            starts_at__gte=datetime.combine(start, datetime.min.time(), zone),
            starts_at__lt=datetime.combine(end + timedelta(days=1), datetime.min.time(), zone),
        )
        if data.get("professional"):
            qs = qs.filter(professional=data["professional"])
        totals = qs.aggregate(
            appointments=Count("id"),
            confirmed=Count("id", filter=Q(status="confirmed")),
            cancelled=Count("id", filter=Q(status="cancelled")),
            completed=Count("id", filter=Q(status="completed")),
            no_show=Count("id", filter=Q(status="no_show")),
            scheduled_amount=Sum("price", filter=Q(status__in=["confirmed", "completed"])),
            completed_amount=Sum("price", filter=Q(status="completed")),
        )
        totals["scheduled_amount"] = str(totals["scheduled_amount"] or "0.00")
        totals["completed_amount"] = str(totals["completed_amount"] or "0.00")
        return Response({"start_date": start, "end_date": end, "currency": "BRL", **totals})
