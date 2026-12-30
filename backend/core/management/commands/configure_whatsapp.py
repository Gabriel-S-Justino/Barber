from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError

from core.models import Tenant
from core.scheduling import audit
from core.tenancy import tenant_scope


class Command(BaseCommand):
    help = "Operator-only: bind a WhatsApp number and environment-secret prefix to a tenant."

    def add_arguments(self, parser):
        parser.add_argument("--tenant", required=True)
        parser.add_argument("--phone-number-id", required=True)
        parser.add_argument("--secret-prefix", required=True)

    def handle(self, *args, **options):
        try:
            tenant = Tenant.objects.get(slug=options["tenant"])
        except Tenant.DoesNotExist:
            raise CommandError("Tenant not found.") from None
        tenant.whatsapp_phone_id = options["phone_number_id"]
        tenant.whatsapp_secret_prefix = options["secret_prefix"]
        try:
            tenant.full_clean()
        except ValidationError as exc:
            raise CommandError(str(exc)) from None
        with tenant_scope(tenant):
            tenant.save(update_fields=["whatsapp_phone_id", "whatsapp_secret_prefix"])
            audit(None, "whatsapp.configured", tenant)
        self.stdout.write("Tenant WhatsApp configuration updated; secret values were not stored.")
