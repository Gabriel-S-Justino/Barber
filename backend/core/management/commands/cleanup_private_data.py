from datetime import timedelta

from django.core.management.base import BaseCommand
from django.utils import timezone

from core.models import (
    AccessToken,
    Conversation,
    IncomingMessage,
    Invitation,
    LoginWindow,
    Outbox,
    PlatformSession,
    PlatformTenantAccess,
    Tenant,
)
from core.tenancy import tenant_scope


class Command(BaseCommand):
    help = "Prune ephemeral auth/conversation/delivery data. Schedule daily. Does not delete bookings or audit."

    def handle(self, *args, **options):
        now = timezone.now()
        AccessToken.objects.filter(expires_at__lt=now).delete()
        PlatformSession.objects.filter(expires_at__lt=now).delete()
        PlatformTenantAccess.objects.filter(expires_at__lt=now).delete()
        LoginWindow.objects.filter(started_at__lt=now - timedelta(days=1)).delete()
        for tenant in Tenant.objects.all().iterator():
            with tenant_scope(tenant):
                Conversation.objects.filter(updated_at__lt=now - timedelta(days=1)).delete()
                Invitation.objects.filter(expires_at__lt=now - timedelta(days=7)).delete()
                IncomingMessage.objects.filter(received_at__lt=now - timedelta(days=14)).delete()
                Outbox.objects.filter(
                    sent_at__isnull=False, sent_at__lt=now - timedelta(days=7)
                ).update(text="", recipient="")
                Outbox.objects.filter(
                    failed_at__isnull=False, failed_at__lt=now - timedelta(days=7)
                ).update(text="", recipient="")
        self.stdout.write("Ephemeral data cleanup completed.")
