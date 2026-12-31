FROM python:3.12-slim-bookworm
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir --require-hashes -r requirements.txt \
    && groupadd --gid 10001 barber \
    && useradd --uid 10001 --gid barber --no-create-home barber
COPY --chown=barber:barber . .
# collectstatic does not connect to the database; build values are public placeholders.
RUN DJANGO_DEBUG=true DJANGO_SECRET_KEY=build-only-public-placeholder-00000000000000000000000000000000 POSTGRES_PASSWORD=build-only python manage.py collectstatic --noinput
USER barber
EXPOSE 9000
CMD ["gunicorn", "config.wsgi:application", "--bind=0.0.0.0:9000", "--workers=2", "--timeout=30", "--max-requests=1000", "--max-requests-jitter=100", "--worker-tmp-dir=/tmp", "--access-logfile=/dev/null"]
