import getpass

from django.contrib.auth import password_validation
from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction

from core.models import Membership, Tenant, User
from core.scheduling import advisory_lock, audit
from core.tenancy import tenant_scope


class Command(BaseCommand):
    help = "Operator-only: provision a barbershop and its first admin. Passwords are entered privately."

    def add_arguments(self, parser):
        parser.add_argument("--slug", required=True)
        parser.add_argument("--name", required=True)
        parser.add_argument("--owner-email", required=True)
        parser.add_argument("--time-zone", default="America/Sao_Paulo")
        parser.add_argument(
            "--no-input", action="store_true", help="Only accepts an existing global identity."
        )

    def handle(self, *args, **options):
        email = options["owner_email"].strip().lower()
        tenant = Tenant(slug=options["slug"], name=options["name"], time_zone=options["time_zone"])
        try:
            tenant.full_clean()
        except ValidationError as exc:
            raise CommandError(str(exc)) from None
        user = User.objects.filter(email=email).first()
        password = None
        if not user:
            if options["no_input"]:
                raise CommandError(
                    "Create the global identity with createsuperuser first, or run interactively."
                )
            user = User(email=email)
            password = getpass.getpass("Owner password: ")
            if password != getpass.getpass("Confirm password: "):
                raise CommandError("Passwords do not match.")
            try:
                user.full_clean(exclude=["password"])
                password_validation.validate_password(password, user)
            except ValidationError as exc:
                raise CommandError(str(exc)) from None
        with transaction.atomic():
            advisory_lock(f"identity:{email}")
            existing = User.objects.filter(email=email).first()
            if existing:
                user = existing
            else:
                user.set_password(password)
                user.save()
            if not user.is_active:
                raise CommandError("Identity is inactive.")
            tenant.save()
            with tenant_scope(tenant):
                member = Membership.objects.create(user=user, name=tenant.name[:80], role="admin")
                audit(user, "tenant.provisioned", member)
        self.stdout.write(f"Provisioned tenant: {tenant.slug}")
