from django.core.management.base import BaseCommand, CommandError
from django.db import connection
from psycopg import sql


class Command(BaseCommand):
    help = (
        "Operator-only: grant a pre-created, non-privileged runtime role access after migrations."
    )

    def add_arguments(self, parser):
        parser.add_argument("--role", required=True)

    def handle(self, *args, **options):
        role = options["role"]
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT rolsuper, rolbypassrls, rolcreatedb, rolcreaterole FROM pg_roles WHERE rolname=%s",
                [role],
            )
            flags = cursor.fetchone()
            if flags is None or any(flags):
                raise CommandError(
                    "Runtime role must exist without SUPERUSER, BYPASSRLS, CREATEDB or CREATEROLE."
                )
            who = sql.Identifier(role)
            cursor.execute(sql.SQL("GRANT USAGE ON SCHEMA public TO {}").format(who))
            cursor.execute(
                "SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename LIKE 'core_%'"
            )
            for (table,) in cursor.fetchall():
                cursor.execute(
                    sql.SQL("GRANT SELECT, INSERT, UPDATE, DELETE ON {} TO {}").format(
                        sql.Identifier(table), who
                    )
                )
            cursor.execute(
                sql.SQL(
                    "REVOKE UPDATE, DELETE ON core_auditevent, core_platformauditevent FROM {}"
                ).format(who)
            )
            cursor.execute(
                sql.SQL("GRANT SELECT, INSERT, UPDATE, DELETE ON django_session TO {}").format(who)
            )
            cursor.execute(
                sql.SQL(
                    "GRANT SELECT, INSERT ON django_admin_log, django_content_type TO {}"
                ).format(who)
            )
            cursor.execute(
                sql.SQL("GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO {}").format(who)
            )
        self.stdout.write(
            "Runtime grants applied, audit changes/deletes revoked. RLS remains enforced."
        )
