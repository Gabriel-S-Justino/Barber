from datetime import datetime, time, timedelta
from zoneinfo import ZoneInfo

from django.utils import timezone
from rest_framework.test import APIClient

from core.models import Customer, Membership, Professional, Service, Tenant, User, WorkingHour

PASSWORD = "Barber!SecureTest42"


def fixtures(password=None):
    from core.tenancy import activate

    tenant = Tenant.objects.create(
        slug="barber",
        name="Barbearia",
        whatsapp_phone_id="123456789",
        whatsapp_secret_prefix="TEST_META",
    )
    activate(tenant)
    admin = User.objects.create_user("owner@example.com", password)
    first = User.objects.create_user("first@example.com", password)
    second = User.objects.create_user("second@example.com", password)
    Membership.objects.create(user=admin, name="Dono", role="admin")
    m = Membership.objects.create(user=first, name="Rafael", role="employee")
    n = Membership.objects.create(user=second, name="Lucas", role="employee")
    p = Professional.objects.create(membership=m, name="Rafael")
    q = Professional.objects.create(membership=n, name="Lucas")
    service = Service.objects.create(name="Corte", duration_minutes=45, price="50.00")
    for professional in (p, q):
        professional.services.add(service)
        WorkingHour.objects.bulk_create(
            [
                WorkingHour(
                    professional=professional, weekday=i, opens_at=time(9), closes_at=time(19)
                )
                for i in range(7)
            ]
        )
    customer = Customer.objects.create(name="Cliente", phone="+5511999999999")
    tomorrow = timezone.now().astimezone(ZoneInfo("America/Sao_Paulo")).date() + timedelta(days=2)
    start = datetime.combine(tomorrow, time(10), ZoneInfo("America/Sao_Paulo"))
    return admin, first, second, p, q, service, customer, start


class ScopedAPIClient(APIClient):
    """Use real bearer authentication, not DRF's bypass, so tenant setup is exercised."""

    def force_authenticate(self, user=None, token=None):
        from core.auth import issue_token

        if user is None:
            self.credentials()
        else:
            raw, _ = issue_token(user)
            self.credentials(HTTP_AUTHORIZATION="Bearer " + raw)
