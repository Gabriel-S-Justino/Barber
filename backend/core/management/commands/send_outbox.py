import re
from datetime import timedelta

import requests
from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from core.models import Conversation, Outbox, Tenant
from core.tenancy import current_tenant, tenant_scope


def send_one():
    """Concurrent workers use SKIP LOCKED. No user-controlled network destination."""
    tenant = current_tenant()
    config = tenant.whatsapp_config()
    with transaction.atomic():
        row = (
            Outbox.objects.select_for_update(skip_locked=True)
            .filter(
                sent_at__isnull=True, failed_at__isnull=True, next_attempt_at__lte=timezone.now()
            )
            .order_by("created_at")
            .first()
        )
        if row is None:
            return False
        conversation = Conversation.objects.filter(phone=row.recipient).first()
        last_inbound = conversation.data.get("last_timestamp", 0) if conversation else 0
        if (
            row.created_at < timezone.now() - timedelta(hours=23)
            or last_inbound < (timezone.now() - timedelta(hours=23)).timestamp()
        ):
            row.failed_at = timezone.now()
            row.save(update_fields=["failed_at"])
            return True
        row.attempts += 1
        try:
            response = requests.post(
                f"https://graph.facebook.com/{settings.WHATSAPP_API_VERSION}/{tenant.whatsapp_phone_id}/messages",
                headers={"Authorization": f"Bearer {config['ACCESS_TOKEN']}"},
                json={
                    "messaging_product": "whatsapp",
                    "to": row.recipient.lstrip("+"),
                    "type": "text",
                    "text": {"body": row.text},
                },
                timeout=(3.05, 10),
                allow_redirects=False,
            )
            if 200 <= response.status_code < 300:
                row.provider_message_id = response.json()["messages"][0]["id"]
                row.sent_at = timezone.now()
            elif response.status_code == 429 or response.status_code >= 500:
                raise requests.RequestException("Transient provider failure")
            else:
                # Includes expired customer-service window: no unapproved template fallback.
                row.failed_at = timezone.now()
        except (requests.RequestException, ValueError, KeyError, IndexError):
            if row.attempts >= 5 or row.created_at < timezone.now() - timedelta(hours=23):
                row.failed_at = timezone.now()
            else:
                row.next_attempt_at = timezone.now() + timedelta(
                    seconds=min(3600, 30 * 2**row.attempts)
                )
        row.save()
        return True


class Command(BaseCommand):
    help = "Send up to --limit pending WhatsApp messages. Schedule every minute."

    def add_arguments(self, parser):
        parser.add_argument("--limit", type=int, default=50)

    def handle(self, *args, **options):
        if not re.fullmatch(r"v\d+\.\d+", settings.WHATSAPP_API_VERSION):
            raise CommandError("Configure a supported Graph API version.")
        count = 0
        for tenant in Tenant.objects.filter(active=True).order_by("id").iterator():
            config = tenant.whatsapp_config()
            if not config["ACCESS_TOKEN"] or not re.fullmatch(
                r"\d+", tenant.whatsapp_phone_id or ""
            ):
                continue
            with tenant_scope(tenant):
                for _ in range(max(0, min(options["limit"], 500))):
                    if not send_one():
                        break
                    count += 1
        self.stdout.write(f"Processed: {count}")
