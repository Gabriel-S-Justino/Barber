from django.apps import apps
from django.core.checks import Error, Tags, register
from django.db import DatabaseError, connection

from .tenancy import TenantModel


@register(Tags.security, deploy=True)
def runtime_database_role(app_configs, **kwargs):
    try:
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT rolsuper, rolbypassrls, rolcreatedb, rolcreaterole FROM pg_roles WHERE rolname=current_user"
            )
            if any(cursor.fetchone()):
                return [
                    Error(
                        "Runtime database role must not have SUPERUSER, BYPASSRLS, CREATEDB or CREATEROLE.",
                        id="core.E001",
                    )
                ]
            tables = [
                model._meta.db_table
                for model in apps.get_app_config("core").get_models()
                if issubclass(model, TenantModel)
            ]
            cursor.execute(
                "SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relname=ANY(%s) AND relrowsecurity AND relforcerowsecurity",
                [tables],
            )
            if cursor.fetchone()[0] != len(tables):
                return [
                    Error(
                        "Tenant RLS migrations must be installed before deployment.", id="core.E002"
                    )
                ]
    except DatabaseError:
        return [Error("Cannot verify production database role and RLS.", id="core.E003")]
    return []
