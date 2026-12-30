"""Defence in depth: same-tenant foreign keys and PostgreSQL row-level security."""
from django.db import migrations
from psycopg import sql

SCOPED = ['membership', 'invitation', 'professional', 'service', 'professionalservice',
          'customer', 'workinghour', 'calendarentry', 'idempotencyrecord', 'auditevent',
          'conversation', 'incomingmessage', 'outbox']
LINKS = [
    ('professional', 'membership', 'membership'),
    ('professionalservice', 'professional', 'professional'),
    ('professionalservice', 'service', 'service'),
    ('workinghour', 'professional', 'professional'),
    ('calendarentry', 'professional', 'professional'),
    ('calendarentry', 'customer', 'customer'),
    ('calendarentry', 'service', 'service'),
    ('calendarentry', 'created_by', 'membership'),
    ('idempotencyrecord', 'entry', 'calendarentry'),
    ('auditevent', 'actor', 'membership'),
]


def install(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        for model in SCOPED:
            table = 'core_' + model
            cursor.execute(sql.SQL('ALTER TABLE {} ADD CONSTRAINT {} UNIQUE (tenant_id, id)').format(
                sql.Identifier(table), sql.Identifier('uq_' + model + '_tenant_id')))
        for model, field, parent in LINKS:
            cursor.execute(sql.SQL('ALTER TABLE {} ADD CONSTRAINT {} FOREIGN KEY (tenant_id, {}) REFERENCES {} (tenant_id, id)').format(
                sql.Identifier('core_' + model), sql.Identifier('fk_' + model + '_' + field + '_tenant'),
                sql.Identifier(field + '_id'), sql.Identifier('core_' + parent)))
        cursor.execute('ALTER TABLE core_membership ADD CONSTRAINT uq_member_token_identity UNIQUE (tenant_id, id, user_id)')
        cursor.execute('ALTER TABLE core_accesstoken ADD CONSTRAINT fk_token_identity FOREIGN KEY (tenant_id, membership_id, user_id) REFERENCES core_membership (tenant_id, id, user_id)')
        for model in SCOPED:
            table = sql.Identifier('core_' + model)
            cursor.execute(sql.SQL('ALTER TABLE {} ENABLE ROW LEVEL SECURITY').format(table))
            cursor.execute(sql.SQL('ALTER TABLE {} FORCE ROW LEVEL SECURITY').format(table))
            cursor.execute(sql.SQL("CREATE POLICY tenant_isolation ON {} USING (tenant_id::text = current_setting('app.tenant_id', true)) WITH CHECK (tenant_id::text = current_setting('app.tenant_id', true))").format(table))


def uninstall(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        for model in SCOPED:
            table = sql.Identifier('core_' + model)
            cursor.execute(sql.SQL('DROP POLICY tenant_isolation ON {}').format(table))
            cursor.execute(sql.SQL('ALTER TABLE {} DISABLE ROW LEVEL SECURITY').format(table))
            cursor.execute(sql.SQL('ALTER TABLE {} NO FORCE ROW LEVEL SECURITY').format(table))
        cursor.execute('ALTER TABLE core_accesstoken DROP CONSTRAINT fk_token_identity')
        cursor.execute('ALTER TABLE core_membership DROP CONSTRAINT uq_member_token_identity')
        for model, field, _ in LINKS:
            cursor.execute(sql.SQL('ALTER TABLE {} DROP CONSTRAINT {}').format(
                sql.Identifier('core_' + model), sql.Identifier('fk_' + model + '_' + field + '_tenant')))
        for model in SCOPED:
            cursor.execute(sql.SQL('ALTER TABLE {} DROP CONSTRAINT {}').format(
                sql.Identifier('core_' + model), sql.Identifier('uq_' + model + '_tenant_id')))


class Migration(migrations.Migration):
    dependencies = [('core', '0001_initial')]
    operations = [migrations.RunPython(install, uninstall)]
