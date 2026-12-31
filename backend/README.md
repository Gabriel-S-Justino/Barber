# Barber API — Django REST multi-tenant

Backend para várias barbearias, com **schema PostgreSQL compartilhado, Row-Level Security (RLS), chaves estrangeiras compostas e escopo obrigatório na aplicação**. Python 3.12, Django 5.2 LTS e Django REST Framework. O Flutter agora usa esta API. As credenciais públicas antigas da demonstração não são criadas no banco. Veja [integração e console Python](../docs/integration.md).

A arquitetura e suas decisões estão em [docs/backend.md](../docs/backend.md).

## Subir localmente

```bash
cd backend
cp .env.example .env
python3 -c 'import secrets; print(secrets.token_urlsafe(64))'
```

Preencha `DJANGO_SECRET_KEY` com um segredo aleatório e gere duas senhas diferentes para `POSTGRES_PASSWORD` (migrações) e `APP_DB_PASSWORD` (runtime). Não há senha padrão. O Compose carrega `.env`; fora dele, configure as variáveis no ambiente do processo.

```bash
docker compose up --build -d api
# Provisionar a primeira barbearia e seu dono; senha é solicitada sem exibição:
docker compose run --rm migrate python manage.py provision_tenant \
  --slug minha-barbearia --name 'Minha Barbearia' --owner-email dono@exemplo.com
curl http://localhost:9000/health/
```

A API local fica em `http://localhost:9000/api/v1/`. PostgreSQL e Redis não publicam portas. A API usa um papel **sem SUPERUSER/BYPASSRLS/DDL**, distinto do migrador, e roda como usuário Linux sem privilégios, com filesystem somente leitura. O serviço `migrate` instala o schema, RLS e grants antes da API.

Para outra unidade, execute `provision_tenant` com outro slug. Se o email já existir, o operador reutiliza a identidade sem alterar a senha. O comando `createsuperuser` cria um **superadmin global**. Seu login e gerenciamento usam `/api/v1/platform/`; acesso aos dados de uma unidade exige delegação temporária explícita. Não use esse comando para donos comuns de barbearia. Veja [superadmin](../docs/superadmin.md).

O Compose é para desenvolvimento isolado e usa banco sem TLS. Produção exige PostgreSQL `verify-full`, Redis `rediss://`, TLS de entrada e `DJANGO_DEBUG=false`. Veja o [guia de operação](../docs/backend.md#implantação).

## Superadmin da plataforma

O superadmin gerencia unidades, usuários e auditoria global; pode acessar uma unidade mediante motivo e token delegado de até 15 minutos. A sessão global dura uma hora e é separada das sessões de tenant. [Criação, endpoints e segurança](../docs/superadmin.md). Instale as novas migrações e reaplique `grant_runtime` no release.

## Login e seleção de barbearia

```http
POST /api/v1/auth/login/
Content-Type: application/json

{"tenant":"minha-barbearia","email":"dono@exemplo.com","password":"sua-senha-forte"}
```

A resposta contém `token`, `expires_at` e `user.membership` (vínculo, papel e profissional). Use `Authorization: Bearer <token>` em chamadas seguintes. A sessão dura 12 horas e fica vinculada a **um único tenant**. Para usar outra unidade, autentique-se nela. Não há header de troca de barbearia: `X-Tenant-ID`/`X-Tenant` são rejeitados. Um usuário pode ser admin em uma unidade e funcionário em outra.

O token é aleatório, o banco guarda apenas seu hash e há até cinco sessões por vínculo. Logout revoga a sessão atual. Troca de senha revoga todas as sessões da identidade, em todas as unidades. Desativar um vínculo revoga somente o acesso àquela barbearia. Tokens não devem ir para URLs, logs ou `SharedPreferences`.

## Equipe por convites

Admin cria um convite:

```http
POST /api/v1/invitations/
Authorization: Bearer <token-admin>
Content-Type: application/json

{"email":"barbeiro@exemplo.com","name":"Rafael","role":"employee"}
```

A resposta 201 mostra `invite_token` uma única vez e `expires_at` (24h). O banco guarda apenas o hash. Compartilhe o convite por canal seguro com a pessoa correta; envio automático por email e verificação de caixa postal não estão implementados. Criar outro convite para o mesmo email/unidade invalida o anterior.

O convidado aceita:

```http
POST /api/v1/auth/accept-invitation/
Content-Type: application/json

{"tenant":"minha-barbearia","email":"barbeiro@exemplo.com","invite_token":"token-recebido","password":"senha-forte"}
```

Para uma identidade nova, define a senha (mínimo 12 caracteres e validadores Django). Para uma já existente, precisa informar **sua senha atual**; um admin de barbearia não pode redefinir a senha global de alguém. A aceitação cria/reativa o vínculo e, para funcionário, seu profissional. Não existe cadastro público sem convite nem endpoint para funcionário promover seu próprio papel.

## Console Python

Acesse `/admin/` com um superadmin. O console permite gestão global de atividade/metadata e consulta de dados da unidade após seleção temporária com motivo. Reutiliza a autorização/revogação da API e mantém a agenda em consulta para não contornar as regras transacionais. Migre, atualize grants e execute `collectstatic` antes de servir por Gunicorn. [Detalhes](../docs/integration.md).

## Endpoints

Todos os caminhos abaixo têm prefixo `/api/v1`. Dados de negócio pertencem à sessão atual; `tenant`, preço, origem ou papel não são aceitos como campos extras nos agendamentos.

| Método e caminho | Acesso / função |
| --- | --- |
| `POST /auth/login/` | Tenant + email + senha → sessão |
| `POST /auth/accept-invitation/` | Aceitação de convite e sessão |
| `GET /auth/me/` | Identidade e vínculo atual |
| `POST /auth/logout/` | Revoga sessão atual |
| `POST /auth/password/` | `current_password`, `new_password`; revoga sessões globais |
| `GET, PATCH /business/` | Dados da unidade atual; somente admin edita nome/fuso |
| `POST /invitations/` | Admin convida admin/funcionário para a própria unidade |
| `GET /accounts/`, `GET /accounts/{membership_id}/` | Admin consulta vínculos locais |
| `POST /accounts/{membership_id}/deactivate/` | Admin desativa outro vínculo local |
| `GET, POST /services/`, `GET, PATCH /services/{id}/` | Consulta autenticada; escrita somente admin |
| `GET /professionals/`, `GET /professionals/{id}/` | Admin vê equipe local; funcionário vê somente a si |
| `PATCH /professionals/{id}/` | Admin edita nome, especialidade, atividade, serviços habilitados |
| `PUT /professionals/{id}/hours/` | Admin substitui expediente semanal |
| `GET /customers/`, `GET, PATCH /customers/{id}/` | Admin consulta/edita clientes locais |
| `GET, POST /appointments/`, `GET /appointments/{id}/` | Admin: unidade inteira; funcionário: sua agenda |
| `POST /appointments/{id}/transfer/` | Somente admin, destino na mesma unidade |
| `POST /appointments/{id}/status/` | Própria agenda ou admin: cancelar, concluir, não comparecimento |
| `POST /appointments/blocks/` | Bloqueio na própria agenda ou por admin |
| `GET /availability/` | Horários/profissionais do tenant, sem dados de clientes |
| `GET /reports/summary/` | Admin: contagens e valores locais, sem cancelamentos nos totais monetários |
| `GET /audit/` | Admin: auditoria local |
| `GET /schema/` | Admin: OpenAPI; cópia estática em `openapi.yaml` |
| `GET, POST /webhooks/whatsapp/{tenant_slug}/` | Challenge / webhook com assinatura da configuração daquela unidade |

Listas: paginação de 50 itens (`count`, `next`, `previous`, `results`). Agenda/relatório aceitam `start_date`, `end_date`, `professional`; máximo 31 dias, padrão hoje no fuso local. Disponibilidade exige `date=AAAA-MM-DD&service=UUID`, com `professional` opcional. IDs de negócios são UUIDs; valores monetários são strings decimais em BRL. Datas de entrada exigem offset ISO 8601 ou `Z`.

### Configurar serviço e expediente

1. Criar serviço com `name`, `duration_minutes`, `price`, `active`.
2. Convidar funcionário e aguardar aceitação.
3. Habilitar serviços em `PATCH /professionals/{id}/`: `{"services":["UUID_SERVICO"]}`.
4. Substituir expediente, segunda=0, domingo=6:

```json
{"hours":[
  {"weekday":0,"opens_at":"09:00","closes_at":"12:00"},
  {"weekday":0,"opens_at":"13:00","closes_at":"19:00"}
]}
```

Repita os turnos para cada dia desejado. Sem expediente ou habilitação não há disponibilidade. Alterar expediente/fuso afeta novas reservas e exibição; não move instantes das reservas existentes.

### Reservar

```json
{
  "customer_name":"João",
  "customer_phone":"+5511999999999",
  "professional":"UUID_DO_PROFISSIONAL",
  "service":"UUID_DO_SERVICO",
  "starts_at":"2027-01-20T10:00:00-03:00",
  "idempotency_key":"4c3df536-1245-405c-98cb-51ab04d3dab4"
}
```

Envie em `POST /appointments/` com data futura real (até 90 dias), inícios a cada 15 minutos e duração inteira dentro de um turno. O servidor determina preço/duração/status e preserva snapshots. Telefone E.164 é único **dentro da unidade**; o mesmo cliente pode existir independentemente em outras barbearias. Nome já cadastrado não é sobrescrito ao reservar.

Uma chave UUID por intenção de reserva, reutilizada após timeout: 201 na primeira criação, 200 no replay idêntico, 409 se reutilizada com dados diferentes ou houver conflito. A chave pertence ao tenant e ao usuário. Consultar disponibilidade não segura o horário.

Transferir: `{"professional":"UUID_DESTINO"}`. Status: `{"status":"cancelled"}`, `completed` ou `no_show`. Conclusão/falta somente após o fim; cancelamento repetido é idempotente. Transferências preservam preço e duração originais, exigem reserva confirmada/futura e são auditadas. Bloqueios recebem `professional`, `starts_at`, `ends_at`, `reason`; liberá-los usa status `cancelled`.

## WhatsApp por tenant

O operador configura o número e a referência aos segredos, sem armazenar seus valores no banco:

```bash
docker compose run --rm migrate python manage.py configure_whatsapp \
  --tenant minha-barbearia --phone-number-id 123456789 --secret-prefix SHOP_ONE
```

No ambiente da API e do worker, configure `SHOP_ONE_APP_SECRET`, `SHOP_ONE_VERIFY_TOKEN` e `SHOP_ONE_ACCESS_TOKEN`. Para outra unidade, use outro prefixo/número conforme sua conta Meta. Cadastre o callback HTTPS `/api/v1/webhooks/whatsapp/minha-barbearia/`. A assinatura e o ID do número recebido são validados contra a configuração desse tenant. `WHATSAPP_API_VERSION` define a versão Graph; confira suporte no painel Meta antes de publicar.

Fluxo: OI → serviço → data → hora → profissional → nome → CONFIRMAR. REINICIAR/CANCELAR reinicia a conversa, sem cancelar reservas existentes. Expira em 30 minutos; menus limitados a 20 serviços/profissionais por etapa. Ao confirmar, revalida disponibilidade e orçamento. Conversas e deduplicação são separadas por tenant, inclusive para o mesmo telefone/ID externo.

```bash
docker compose --profile whatsapp up -d worker
# Alternativa, executar periodicamente:
python manage.py send_outbox --limit 50
```

O worker percorre tenants ativos, limita cada lote por tenant e só usa suas próprias credenciais/filas. O envio tem TLS, timeout, sem redirects, até cinco tentativas e backoff. Reserva, auditoria e outbox são atômicas; falha de envio não desfaz reserva. Entrega pode duplicar notificação após falha ambígua, mas não duplica reserva. Mensagens de texto só dentro da janela de atendimento, com limite conservador de 23h na fila. Lembretes externos exigem templates/consentimento e não estão automatizados.

Meta foi simulada nos testes. Número comercial, segredos, aprovação e homologação real ainda são necessários.

## Testar

Requer PostgreSQL real e um usuário de testes com `CREATEDB`/capacidade de criar o papel temporário dos testes RLS. Nunca use a credencial runtime para migrations ou para criar o banco de testes.

```bash
python3 -m venv .venv
.venv/bin/pip install --require-hashes -r requirements-dev.txt
# Configure as variáveis locais; fora do Docker, POSTGRES_HOST=127.0.0.1.
.venv/bin/ruff check .
.venv/bin/ruff format --check .
.venv/bin/python manage.py makemigrations --check --dry-run
.venv/bin/python -m coverage run --source=core --omit='*/migrations/*,*/tests/*' manage.py test core --settings=config.test_settings --noinput
.venv/bin/python -m coverage report
.venv/bin/python manage.py spectacular --validate --file openapi.yaml --settings=config.test_settings
.venv/bin/pip-audit --disable-pip -r requirements.txt
```

A suíte inclui concorrência em conexões distintas, IDOR, referências cruzadas, papéis diferentes para a mesma identidade, sessões, convites, fuso por tenant, RLS com papel sem privilégios e webhook/outbox. `config.test_settings` é exclusivo de testes, nunca de um serviço publicado.
