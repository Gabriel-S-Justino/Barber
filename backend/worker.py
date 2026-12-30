"""Small supervised outbox worker; never prints recipient, tokens or provider payloads."""

import logging
import os
import signal
from threading import Event

import django
from django.core.management import call_command
from django.db import close_old_connections

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
stop = Event()
signal.signal(signal.SIGTERM, lambda *_: stop.set())
signal.signal(signal.SIGINT, lambda *_: stop.set())
while not stop.is_set():
    try:
        close_old_connections()
        call_command("send_outbox", limit=50)
    except Exception as exc:
        logging.error("Outbox cycle failed: %s", type(exc).__name__)
    stop.wait(30)
