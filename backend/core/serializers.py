import re

from rest_framework import serializers

from .models import (
    AuditEvent,
    CalendarEntry,
    Customer,
    Membership,
    Professional,
    Service,
    Tenant,
    User,
    WorkingHour,
    phone_validator,
)


class StrictSerializer(serializers.Serializer):
    def to_internal_value(self, data):
        if isinstance(data, dict):
            unknown = set(data) - set(self.fields)
            readonly = {k for k in data if k in self.fields and self.fields[k].read_only}
            if unknown or readonly:
                raise serializers.ValidationError(
                    {k: "Campo não permitido." for k in unknown | readonly}
                )
        return super().to_internal_value(data)


class StrictModelSerializer(StrictSerializer, serializers.ModelSerializer):
    pass


class TenantSerializer(StrictModelSerializer):
    class Meta:
        model = Tenant
        fields = ["id", "slug", "name", "time_zone"]
        read_only_fields = ["id", "slug"]


class MembershipSerializer(serializers.ModelSerializer):
    email = serializers.EmailField(source="user.email", read_only=True)
    professional_id = serializers.UUIDField(source="professional.pk", read_only=True, default=None)

    class Meta:
        model = Membership
        fields = ["id", "email", "name", "role", "active", "professional_id"]


class UserSerializer(serializers.ModelSerializer):
    membership = MembershipSerializer(read_only=True)
    platform_role = serializers.CharField(read_only=True, allow_null=True)
    access_role = serializers.CharField(source="role", read_only=True)

    class Meta:
        model = User
        fields = ["id", "email", "membership", "platform_role", "access_role"]


class LoginSerializer(StrictSerializer):
    tenant = serializers.SlugField(max_length=63)
    email = serializers.EmailField(max_length=254)
    password = serializers.CharField(write_only=True, max_length=128, trim_whitespace=False)


class TokenSerializer(serializers.Serializer):
    token = serializers.CharField()
    expires_at = serializers.DateTimeField()
    user = UserSerializer()


class PasswordSerializer(StrictSerializer):
    current_password = serializers.CharField(write_only=True, max_length=128, trim_whitespace=False)
    new_password = serializers.CharField(write_only=True, max_length=128, trim_whitespace=False)


class InvitationCreateSerializer(StrictSerializer):
    email = serializers.EmailField(max_length=254)
    name = serializers.CharField(max_length=80)
    role = serializers.ChoiceField(choices=Membership.Role.choices)


class InvitationAcceptSerializer(LoginSerializer):
    invite_token = serializers.CharField(write_only=True, max_length=128)


class InvitationResultSerializer(serializers.Serializer):
    invite_token = serializers.CharField()
    expires_at = serializers.DateTimeField()


class TenantRelatedField(serializers.PrimaryKeyRelatedField):
    def __init__(self, *, model, active_only=False, **kwargs):
        self.model = model
        self.active_only = active_only
        super().__init__(queryset=model.unscoped.none(), **kwargs)

    def get_queryset(self):
        qs = self.model.objects.all()
        return qs.filter(active=True) if self.active_only else qs


class ServiceSerializer(StrictModelSerializer):
    class Meta:
        model = Service
        fields = ["id", "name", "duration_minutes", "price", "active"]
        read_only_fields = ["id"]


class HourSerializer(StrictModelSerializer):
    class Meta:
        model = WorkingHour
        fields = ["weekday", "opens_at", "closes_at"]


class HoursRequestSerializer(StrictSerializer):
    hours = HourSerializer(many=True, max_length=28)


class ProfessionalSerializer(StrictModelSerializer):
    working_hours = HourSerializer(many=True, read_only=True)
    services = TenantRelatedField(model=Service, many=True, required=False)

    class Meta:
        model = Professional
        fields = ["id", "name", "specialty", "active", "services", "working_hours"]
        read_only_fields = ["id"]


class CustomerSerializer(StrictModelSerializer):
    class Meta:
        model = Customer
        fields = ["id", "name", "phone", "created_at"]
        read_only_fields = ["id", "created_at"]


class AwareDateTimeField(serializers.DateTimeField):
    def to_internal_value(self, value):
        if not isinstance(value, str) or not re.search(r"(?:Z|[+-]\d{2}:\d{2})$", value):
            raise serializers.ValidationError("Informe um instante ISO 8601 com fuso horário.")
        return super().to_internal_value(value)


class BookingCreateSerializer(StrictSerializer):
    customer_name = serializers.CharField(max_length=80)
    customer_phone = serializers.CharField(max_length=16, validators=[phone_validator])
    professional = TenantRelatedField(model=Professional)
    service = TenantRelatedField(model=Service)
    starts_at = AwareDateTimeField()
    idempotency_key = serializers.UUIDField()


class BlockCreateSerializer(StrictSerializer):
    professional = TenantRelatedField(model=Professional)
    starts_at = AwareDateTimeField()
    ends_at = AwareDateTimeField()
    reason = serializers.CharField(max_length=200)


class EntrySerializer(serializers.ModelSerializer):
    customer = CustomerSerializer(read_only=True)
    professional_name = serializers.CharField(source="professional.name", read_only=True)

    class Meta:
        model = CalendarEntry
        fields = [
            "id",
            "kind",
            "status",
            "professional",
            "professional_name",
            "customer",
            "service",
            "service_name",
            "duration_minutes",
            "price",
            "starts_at",
            "ends_at",
            "source",
            "reason",
            "created_at",
            "updated_at",
        ]
        read_only_fields = fields


class TransferSerializer(StrictSerializer):
    professional = TenantRelatedField(model=Professional)


class StatusSerializer(StrictSerializer):
    status = serializers.ChoiceField(choices=["cancelled", "completed", "no_show"])


class AvailabilityQuerySerializer(StrictSerializer):
    date = serializers.DateField()
    service = TenantRelatedField(model=Service, active_only=True)
    professional = TenantRelatedField(model=Professional, required=False)


class EntryQuerySerializer(StrictSerializer):
    page = serializers.IntegerField(min_value=1, required=False)
    start_date = serializers.DateField(required=False)
    end_date = serializers.DateField(required=False)
    professional = serializers.UUIDField(required=False)


class AuditSerializer(serializers.ModelSerializer):
    class Meta:
        model = AuditEvent
        fields = ["id", "actor", "action", "object_id", "changes", "created_at"]
