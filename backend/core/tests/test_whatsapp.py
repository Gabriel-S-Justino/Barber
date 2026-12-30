import hashlib
import hmac
import json
import os
from datetime import timedelta
from unittest.mock import Mock, patch

import requests
from django.test import TestCase
from django.utils import timezone

from core.management.commands.send_outbox import send_one
from core.models import CalendarEntry, Conversation, IncomingMessage, Outbox

from .base import fixtures


@patch.dict(
    os.environ,
    {
        "TEST_META_APP_SECRET": "unit-test-secret",
        "TEST_META_VERIFY_TOKEN": "unit-test-verify",
        "TEST_META_ACCESS_TOKEN": "unit-test-token",
    },
)
class WhatsAppTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin, cls.first, cls.second, cls.p, cls.q, cls.service, cls.customer, cls.start = (
            fixtures()
        )

    def message(self, text="Oi", mid=None, timestamp=None):
        return {
            "id": mid or f"message-{IncomingMessage.objects.count()}",
            "from": "5511888888888",
            "timestamp": str(timestamp or int(timezone.now().timestamp())),
            "type": "text",
            "text": {"body": text},
        }

    def send(self, text="Oi", mid=None, signature=True, message=None):
        payload = {
            "object": "whatsapp_business_account",
            "entry": [
                {
                    "changes": [
                        {
                            "value": {
                                "metadata": {"phone_number_id": "123456789"},
                                "messages": [message or self.message(text, mid)],
                            }
                        }
                    ]
                }
            ],
        }
        raw = json.dumps(payload).encode()
        sig = (
            "sha256=" + hmac.new(b"unit-test-secret", raw, hashlib.sha256).hexdigest()
            if signature
            else "bad"
        )
        return self.client.post(
            "/api/v1/webhooks/whatsapp/barber/",
            raw,
            content_type="application/json",
            HTTP_X_HUB_SIGNATURE_256=sig,
        )

    def test_signature_required_and_unsigned_body_ignored(self):
        self.assertEqual(self.send(signature=False).status_code, 403)
        self.assertEqual(IncomingMessage.objects.count(), 0)
        self.assertEqual(self.send().status_code, 200)

    def test_challenge_validated(self):
        url = "/api/v1/webhooks/whatsapp/barber/"
        self.assertEqual(
            self.client.get(
                url, {"hub.mode": "subscribe", "hub.verify_token": "wrong", "hub.challenge": "123"}
            ).status_code,
            403,
        )
        response = self.client.get(
            url,
            {
                "hub.mode": "subscribe",
                "hub.verify_token": "unit-test-verify",
                "hub.challenge": "123",
            },
        )
        self.assertEqual(response.content, b"123")

    def test_delivery_is_deduplicated(self):
        self.send(mid="same")
        self.send(mid="same")
        self.assertEqual(IncomingMessage.objects.count(), 1)
        self.assertEqual(Outbox.objects.count(), 1)

    def test_end_to_end_booking_only_on_confirmation(self):
        for text in ["Oi", "1", self.start.date().isoformat(), "10:00", "1", "João"]:
            self.assertEqual(self.send(text).status_code, 200)
        self.assertEqual(CalendarEntry.objects.count(), 0)
        self.assertEqual(Conversation.objects.get().state, "confirm")
        self.assertEqual(self.send("CONFIRMAR", mid="confirm").status_code, 200)
        entry = CalendarEntry.objects.get()
        self.assertEqual(entry.source, "whatsapp")
        self.assertEqual(entry.customer.name, "João")
        self.assertEqual(str(entry.price), str(self.service.price))
        self.assertEqual(Outbox.objects.filter(dedup_key__startswith="booking:").count(), 1)
        self.send("CONFIRMAR", mid="confirm")
        self.assertEqual(CalendarEntry.objects.count(), 1)

    def test_out_of_order_message_does_not_rewind(self):
        self.send("Oi")
        before = Conversation.objects.get().data
        self.send(
            message=self.message("1", mid="late", timestamp=int(timezone.now().timestamp()) - 10)
        )
        c = Conversation.objects.get()
        self.assertEqual(c.state, "service")
        self.assertEqual(c.data, before)

    def test_stale_delivery_ignored(self):
        self.send(message=self.message(timestamp=int(timezone.now().timestamp()) - 90000))
        self.assertEqual(IncomingMessage.objects.count(), 0)

    def test_changed_quote_requires_restart(self):
        for text in ["Oi", "1", self.start.date().isoformat(), "10:00", "1", "João"]:
            self.send(text)
        self.service.price = "75.00"
        self.service.save()
        self.send("CONFIRMAR")
        self.assertEqual(CalendarEntry.objects.count(), 0)
        self.assertEqual(Conversation.objects.get().state, "service")

    def test_session_expires(self):
        self.send("Oi")
        self.send("1")
        Conversation.objects.update(updated_at=timezone.now() - timedelta(minutes=31))
        self.send(self.start.date().isoformat())
        self.assertEqual(Conversation.objects.get().state, "service")

    @patch.dict(os.environ, {"TEST_META_APP_SECRET": ""})
    def test_missing_credentials_fail_closed(self):
        self.assertEqual(self.send().status_code, 503)

    def test_oversized_payload(self):
        response = self.client.post(
            "/api/v1/webhooks/whatsapp/barber/", b"x" * 262145, content_type="application/json"
        )
        self.assertEqual(response.status_code, 413)

    @patch("core.management.commands.send_outbox.requests.post")
    def test_outbox_success_marks_sent(self, post):
        self.send()
        post.return_value = Mock(
            status_code=200, json=lambda: {"messages": [{"id": "provider-id"}]}
        )
        self.assertTrue(send_one())
        row = Outbox.objects.get()
        self.assertIsNotNone(row.sent_at)
        self.assertEqual(row.provider_message_id, "provider-id")
        self.assertFalse(send_one())
        kwargs = post.call_args.kwargs
        self.assertFalse(kwargs["allow_redirects"])
        self.assertEqual(kwargs["timeout"], (3.05, 10))

    @patch("core.management.commands.send_outbox.requests.post", side_effect=requests.Timeout)
    def test_outbox_retry_does_not_rollback_booking(self, post):
        for text in ["Oi", "1", self.start.date().isoformat(), "10:00", "1", "João", "CONFIRMAR"]:
            self.send(text)
        self.assertTrue(send_one())
        self.assertEqual(CalendarEntry.objects.count(), 1)
        row = Outbox.objects.order_by("created_at").first()
        self.assertIsNone(row.sent_at)
        self.assertIsNone(row.failed_at)
        self.assertEqual(row.attempts, 1)
        self.assertGreater(row.next_attempt_at, timezone.now())

    @patch("core.management.commands.send_outbox.requests.post")
    def test_permanent_provider_failure_is_not_retried(self, post):
        self.send()
        post.return_value = Mock(status_code=400)
        send_one()
        self.assertIsNotNone(Outbox.objects.get().failed_at)
        self.assertFalse(send_one())
