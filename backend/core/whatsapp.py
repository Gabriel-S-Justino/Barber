"""Signed Meta webhook and transactionally deduplicated, bounded conversation."""

import hashlib
import hmac
import json
import re
import uuid
from datetime import date, datetime, timedelta

from django.conf import settings
from django.core.exceptions import RequestDataTooBig
from django.db import transaction
from django.http import HttpResponse, JsonResponse
from django.utils import timezone
from django.views.decorators.csrf import csrf_exempt
from django.views.decorators.http import require_http_methods
from rest_framework.exceptions import APIException

from .models import (
    Conversation,
    Customer,
    IncomingMessage,
    Outbox,
    Professional,
    Service,
    Tenant,
    phone_validator,
)
from .scheduling import availability, create_booking, local
from .tenancy import activate


def reply(message_id, phone, text):
    Outbox.objects.get_or_create(
        dedup_key=f"reply:{message_id}",
        defaults={"recipient": phone, "text": text, "next_attempt_at": timezone.now()},
    )


def reset(conversation):
    choices = list(Service.objects.filter(active=True).values_list("id", "name")[:20])
    conversation.state = "service"
    conversation.data = {"services": [str(pk) for pk, _ in choices], "key": str(uuid.uuid4())}
    if not choices:
        return "Não há serviços disponíveis. Entre em contato com a barbearia."
    return (
        "Escolha o serviço pelo número:\n"
        + "\n".join(f"{i + 1}. {name}" for i, (_, name) in enumerate(choices))
        + "\nDigite REINICIAR a qualquer momento."
    )


def handle_text(c, text):
    text = text.strip()
    if text.upper() in ["OI", "OLÁ", "OLA", "MENU", "REINICIAR", "CANCELAR"] or c.state == "done":
        return reset(c)
    if c.state == "service":
        try:
            index = int(text) - 1
            if index < 0:
                raise ValueError()
            service = Service.objects.get(pk=c.data["services"][index], active=True)
        except (ValueError, IndexError, KeyError, Service.DoesNotExist):
            return reset(c)
        c.data["service"] = str(service.pk)
        c.state = "date"
        return "Qual a data? Use AAAA-MM-DD, por exemplo 2027-01-20."
    service = Service.objects.filter(pk=c.data.get("service"), active=True).first()
    if not service:
        return reset(c)
    professionals = Professional.objects.filter(
        active=True, membership__user__is_active=True, membership__active=True, services=service
    )
    if c.state == "date":
        try:
            day = date.fromisoformat(text)
            slots = availability(day, service, professionals)
        except (ValueError, APIException):
            return "Data inválida. Informe uma data futura, até 90 dias, em AAAA-MM-DD."
        if not slots:
            return "Não há horários disponíveis nesta data. Informe outra data (AAAA-MM-DD)."
        c.data["date"] = day.isoformat()
        c.state = "time"
        times = [datetime.fromisoformat(s["starts_at"]).strftime("%H:%M") for s in slots]
        return "Escolha um horário (HH:MM):\n" + ", ".join(times)
    if c.state == "time":
        if not re.fullmatch(r"\d{2}:\d{2}", text):
            return "Use HH:MM, por exemplo 10:30."
        slots = availability(date.fromisoformat(c.data["date"]), service, professionals)
        selected = next(
            (s for s in slots if datetime.fromisoformat(s["starts_at"]).strftime("%H:%M") == text),
            None,
        )
        if not selected:
            c.state = "date"
            return "Horário indisponível. Informe novamente a data (AAAA-MM-DD)."
        c.data["start"] = selected["starts_at"]
        c.data["professionals"] = [p["id"] for p in selected["professionals"][:20]]
        c.state = "professional"
        return "Escolha o profissional pelo número:\n" + "\n".join(
            f"{i + 1}. {p['name']}" for i, p in enumerate(selected["professionals"][:20])
        )
    if c.state == "professional":
        try:
            index = int(text) - 1
            if index < 0:
                raise ValueError()
            professional = professionals.get(pk=c.data["professionals"][index])
        except (ValueError, IndexError, Professional.DoesNotExist):
            return "Selecione um dos números de profissional enviados ou digite REINICIAR."
        c.data["professional"] = str(professional.pk)
        c.state = "name"
        return "Qual o seu nome? (Até 80 caracteres.)"
    if c.state == "name":
        if not 1 <= len(text) <= 80 or any(ord(char) < 32 for char in text):
            return "Informe um nome entre 1 e 80 caracteres, sem quebras de linha."
        c.data["name"] = text
        c.state = "confirm"
        p = professionals.filter(pk=c.data["professional"]).first()
        if not p:
            return reset(c)
        # Persist quoted catalogue values; do not silently charge a changed price.
        c.data["price"] = str(service.price)
        c.data["duration"] = service.duration_minutes
        return f"{text}, confirme: {service.name}, {local(datetime.fromisoformat(c.data['start'])):%d/%m/%Y %H:%M}, {p.name}, R$ {service.price:.2f}. Digite CONFIRMAR ou REINICIAR."
    if c.state == "confirm":
        if text.upper() != "CONFIRMAR":
            return "Digite CONFIRMAR para reservar ou REINICIAR para alterar."
        # The service layer acquires the same catalogue lock. Hold it while checking quote.
        p = professionals.filter(pk=c.data["professional"]).first()
        if not p:
            return reset(c)
        # Lock ordering matches create_booking: professional, then service.
        Professional.objects.select_for_update().get(pk=p.pk)
        service = Service.objects.select_for_update().get(pk=service.pk)
        if str(service.price) != c.data["price"] or service.duration_minutes != c.data["duration"]:
            return "O serviço foi atualizado. " + reset(c)
        customer, _ = Customer.objects.get_or_create(
            phone=c.phone, defaults={"name": c.data["name"]}
        )
        try:
            create_booking(
                actor=None,
                customer=customer,
                professional=p,
                service=service,
                starts_at=datetime.fromisoformat(c.data["start"]),
                key=uuid.UUID(c.data["key"]),
                source="whatsapp",
            )
        except APIException:
            c.state = "date"
            return "Este horário não está mais disponível. Informe outra data (AAAA-MM-DD)."
        c.state = "done"
        c.data = {}
        # Booking confirmation was enqueued in the same transaction.
        return None
    return reset(c)


def process_message(message):
    message_id = message["id"]
    phone = "+" + message["from"]
    phone_validator(phone)
    timestamp = int(message["timestamp"])
    now = timezone.now()
    if timestamp > now.timestamp() + 300 or timestamp < now.timestamp() - 86400:
        return  # Stale deliveries cannot create bookings.
    with transaction.atomic():
        _, created = IncomingMessage.objects.get_or_create(message_id=message_id)
        if not created:
            return
        Conversation.objects.get_or_create(phone=phone)
        c = Conversation.objects.select_for_update().get(phone=phone)
        if timestamp < c.data.get("last_timestamp", 0):
            return  # Do not rewind a conversation on an out-of-order delivery.
        if message.get("type") != "text":
            c.data["last_timestamp"] = timestamp
            c.save()
            reply(
                message_id,
                phone,
                "Envie uma mensagem de texto para agendar. Digite OI para iniciar.",
            )
            return
        if now - c.updated_at > timedelta(minutes=30) or not c.data:
            response = reset(c)
        else:
            response = handle_text(c, message.get("text", {}).get("body", ""))
        c.data["last_timestamp"] = timestamp
        c.save()
        if response:
            reply(message_id, phone, response)


@csrf_exempt
@require_http_methods(["GET", "POST"])
def webhook(request, tenant_slug):
    tenant = Tenant.objects.filter(slug=tenant_slug, active=True).first()
    if tenant is None:
        return HttpResponse(status=403)
    config = tenant.whatsapp_config()
    activate(tenant)
    if request.method == "GET":
        token = request.GET.get("hub.verify_token", "")
        if (
            config["VERIFY_TOKEN"]
            and request.GET.get("hub.mode") == "subscribe"
            and hmac.compare_digest(token.encode(), config["VERIFY_TOKEN"].encode())
        ):
            challenge = request.GET.get("hub.challenge", "")
            if challenge.isdigit() and len(challenge) <= 100:
                return HttpResponse(challenge, content_type="text/plain")
        return HttpResponse(status=403)
    if not config["APP_SECRET"] or not tenant.whatsapp_phone_id:
        return HttpResponse(status=503)
    try:
        raw = request.body
    except RequestDataTooBig:
        return HttpResponse(status=413)
    if len(raw) > settings.DATA_UPLOAD_MAX_MEMORY_SIZE:
        return HttpResponse(status=413)
    expected = "sha256=" + hmac.new(config["APP_SECRET"].encode(), raw, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(request.headers.get("X-Hub-Signature-256", ""), expected):
        return HttpResponse(status=403)
    try:
        payload = json.loads(raw)
        if payload.get("object") != "whatsapp_business_account" or not isinstance(
            payload.get("entry"), list
        ):
            raise ValueError()
        messages = []
        for entry in payload["entry"]:
            for change in entry.get("changes", []):
                value = change.get("value", {})
                if value.get("metadata", {}).get("phone_number_id") != tenant.whatsapp_phone_id:
                    continue
                for m in value.get("messages", []):
                    if not (
                        isinstance(m.get("id"), str)
                        and 1 <= len(m["id"]) <= 255
                        and re.fullmatch(r"[1-9]\d{7,14}", m.get("from", ""))
                        and str(m.get("timestamp", "")).isdigit()
                    ):
                        raise ValueError()
                    if m.get("type") == "text" and (
                        not isinstance(m.get("text", {}).get("body"), str)
                        or len(m["text"]["body"]) > 4096
                    ):
                        raise ValueError()
                    messages.append(m)
        if len(messages) > 100:
            raise ValueError()
    except (ValueError, TypeError, AttributeError, KeyError):
        return HttpResponse(status=400)
    # A provider batch is atomic. DB failure returns 500 so Meta can retry.
    with transaction.atomic():
        for message in messages:
            process_message(message)
    return JsonResponse({"received": True})
