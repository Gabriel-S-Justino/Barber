from rest_framework import serializers

from .models import PlatformAuditEvent, Tenant, User
from .serializers import StrictModelSerializer, StrictSerializer


class PlatformLoginSerializer(StrictSerializer):
    email = serializers.EmailField(max_length=254)
    password = serializers.CharField(write_only=True, max_length=128, trim_whitespace=False)


class PlatformUserSerializer(serializers.ModelSerializer):
    platform_role = serializers.CharField(read_only=True, allow_null=True)

    class Meta:
        model = User
        fields = ["id", "email", "first_name", "last_name", "is_active", "platform_role"]


class PlatformTokenSerializer(serializers.Serializer):
    token = serializers.CharField()
    expires_at = serializers.DateTimeField()
    user = PlatformUserSerializer()


class PlatformTenantSerializer(StrictModelSerializer):
    class Meta:
        model = Tenant
        fields = ["id", "slug", "name", "time_zone", "active"]
        read_only_fields = ["id", "slug", "active"]


class PlatformTenantCreateSerializer(StrictModelSerializer):
    owner_email = serializers.EmailField(max_length=254)
    owner_name = serializers.CharField(max_length=80)

    class Meta:
        model = Tenant
        fields = ["slug", "name", "time_zone", "owner_email", "owner_name"]


class PlatformTenantCreatedSerializer(serializers.Serializer):
    tenant = PlatformTenantSerializer()
    invite_token = serializers.CharField()
    expires_at = serializers.DateTimeField()


class TenantAccessSerializer(StrictSerializer):
    reason = serializers.CharField(min_length=10, max_length=300)


class TenantAccessResultSerializer(serializers.Serializer):
    token = serializers.CharField()
    expires_at = serializers.DateTimeField()
    tenant = PlatformTenantSerializer()


class PlatformAuditSerializer(serializers.ModelSerializer):
    class Meta:
        model = PlatformAuditEvent
        fields = ["id", "actor", "tenant", "action", "object_id", "changes", "created_at"]
