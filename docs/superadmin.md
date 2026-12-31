# Superadmin da plataforma

O **superadmin** gerencia a aplicação inteira. O **admin** continua sendo dono/TI de uma barbearia; o **funcionário** opera a própria agenda. Nenhum vínculo de tenant pode receber `role=superadmin`: o cargo global usa os indicadores Django `is_superuser` e `is_staff`, com identidade ativa. As permissões são verificadas no servidor em cada autenticação.

| Capacidade | Superadmin | Admin | Funcionário |
| --- | --- | --- | --- |
| Listar/criar/editar barbearias | Sim | Própria unidade, edição limitada | Consulta da própria unidade |
| Suspender/reativar barbearias | Sim | Não | Não |
| Listar usuários globais e bloquear/reativar acesso global | Sim | Não | Não |
| Consultar auditoria global | Sim | Não | Não |
| Operar catálogo/equipe/agenda de uma unidade | Com delegação explícita temporária | Própria unidade | Própria agenda; catálogo somente leitura |
| Criar outros superadmins pela API | Não; somente operação CLI privilegiada | Não | Não |

## Criar a primeira conta

Com credencial de migração/operador, depois de instalar migrações e atualizar grants:

```bash
cd backend
python manage.py migrate
python manage.py grant_runtime --role barber_app
python manage.py createsuperuser
```

No Compose:

```bash
docker compose run --rm migrate python manage.py createsuperuser
```

O comando solicita email e senha sem exibi-la e aplica os validadores do Django. Não há conta/senha pública padrão. **Contas anteriormente criadas por `createsuperuser` passam a ter o acesso global descrito aqui**; revise quem possui essas flags antes do release. Donos de barbearias comuns devem ser cadastrados por `provision_tenant`/convite, sem `createsuperuser`.

O cargo global não é um papel do banco PostgreSQL. A API continua rodando com `barber_app`, sem SUPERUSER, BYPASSRLS ou DDL. Não conceda permissões de banco maiores para habilitar o superadmin da aplicação.

## Login global

```http
POST /api/v1/platform/auth/login/
Content-Type: application/json

{"email":"superadmin@exemplo.com","password":"sua-senha-forte"}
```

A resposta contém `user.platform_role: "superadmin"`, um token com prefixo `platform_` e validade de uma hora. Não recebe `tenant`. O banco guarda somente o hash do token; até três sessões globais por usuário. Login compartilha a proteção persistente contra tentativas excessivas e não revela se o email existe ou se possui o cargo.

| Endpoint `/api/v1/platform` | Finalidade |
| --- | --- |
| `POST /auth/login/` | Autenticar superadmin |
| `GET /auth/me/` | Consultar identidade global |
| `POST /auth/logout/` | Revogar sessão global e suas delegações |
| `POST /auth/password/` | Trocar senha e revogar todas as sessões da identidade |
| `GET, POST /tenants/` | Listar/criar barbearias |
| `GET, PATCH /tenants/{id}/` | Consultar/editar nome e fuso; slug/atividade não são alteráveis no PATCH |
| `POST /tenants/{id}/suspend/` | Suspender unidade e revogar suas sessões normais/delegadas |
| `POST /tenants/{id}/activate/` | Reativar unidade; não restaura tokens revogados |
| `POST /tenants/{id}/access/` | Emitir acesso delegado, com justificativa |
| `GET /users/`, `GET /users/{id}/` | Consultar identidades globais sem hashes/senhas/segredos |
| `POST /users/{id}/deactivate/` | Bloquear identidade em todas as unidades e revogar suas sessões |
| `POST /users/{id}/activate/` | Reativar identidade; novo login obrigatório |
| `GET /audit/` | Consultar auditoria global |
| `GET /schema/` | Consultar OpenAPI autenticada pela sessão global |

Listas mantêm paginação de 50 registros. Não há exclusão física de usuários/barbearias nem endpoint HTTP para atribuir `is_superuser`/`is_staff`. Não é permitido desativar a própria conta global. Um lock e revalidação do ator impedem que dois superadmins desativem um ao outro simultaneamente e deixem a aplicação sem acesso administrativo.

## Criar uma barbearia

```http
POST /api/v1/platform/tenants/
Authorization: Bearer <platform_token>
Content-Type: application/json

{"slug":"nova-barbearia","name":"Nova Barbearia","time_zone":"America/Sao_Paulo","owner_email":"dono@exemplo.com","owner_name":"Dono"}
```

Retorna a unidade, `invite_token` e `expires_at`. O superadmin entrega o convite por canal seguro; o dono aceita em `/api/v1/auth/accept-invitation/` como no fluxo existente. O dono não ganha acesso global. Se já existir como identidade, precisa comprovar sua senha atual; a criação não redefine credenciais de terceiros.

## Acessar uma unidade

O token `platform_` é exclusivo do controle global e não acessa `/api/v1/services/`, agenda e demais recursos locais. Para operar uma unidade:

```http
POST /api/v1/platform/tenants/UUID_DA_UNIDADE/access/
Authorization: Bearer <platform_token>
Content-Type: application/json

{"reason":"Atender solicitação de suporte da unidade"}
```

Recebe token `support_` com validade de **até 15 minutos**, limitada à validade da sessão global. Use esse token nos endpoints locais normais. O superadmin ganha capacidade de admin **somente naquela unidade e naquela delegação**, sem criar/alterar um membership. Isso preserva um vínculo de funcionário que a mesma pessoa já possua. Solicitar outro acesso à mesma unidade na mesma sessão revoga a delegação anterior.

O token delegado não acessa o controle global, não muda tenant por header e não lê objetos de outra barbearia. Managers, constraints e RLS continuam ativos. Para mudar de unidade, emitir outra delegação explicitamente pelo controle global. Unidades suspensas precisam ser reativadas antes do acesso.

A concessão registra motivo, ator e tenant tanto na auditoria global como na local. Mutações feitas com delegação geram auditoria global com o ator real e auditoria local com `platform_actor_id`, sem inventar um funcionário como autor. Tokens e senhas nunca são registrados. A auditoria global recebe grants de SELECT/INSERT, com UPDATE/DELETE revogados da credencial runtime.

Logout global, expiração, troca de senha, desativação ou remoção das flags do cargo invalidam também os acessos delegados. Logout no endpoint local revoga somente aquela delegação. Operações já autorizadas e em andamento não são canceladas retroativamente.

## Limites e validação

O Flutter inclui login/painel de superadmin integrado à API; o Django Admin está disponível em `/admin/`. Consulte [integração](integration.md). O cargo não recebe acesso a segredos de ambiente ou comandos de infraestrutura pela API. Número/segredos Meta continuam configurados por operação controlada, sem expor seus valores no painel global.

A suíte cobre login global, rejeição de admin/funcionário/staff isolado, separação de tokens, delegação e RLS com papel sem privilégios, auditoria nos dois escopos, revogação, suspensão/reativação, convite de dono, senha global, limite de sessões e corrida entre superadmins. MFA e recuperação automática de senha permanecem pendências; usar credenciais exclusivas e proteger o acesso global na implantação.
