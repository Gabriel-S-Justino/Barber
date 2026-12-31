# Arquitetura do backend multi-tenant

## Decisão inicial

O backend nasce multi-tenant: cada barbearia é um `Tenant`. A implementação usa **banco e schema PostgreSQL compartilhados**, com isolamento em três camadas:

1. **Aplicação:** contexto obrigatório por requisição/tarefa e managers que filtram o tenant e recusam consultas sem contexto.
2. **Integridade:** FKs compostas impedem ligar registros de tenants diferentes, mesmo com IDs válidos.
3. **Banco:** Row-Level Security com `ENABLE` e `FORCE`, aplicada com papel runtime sem SUPERUSER/BYPASSRLS/DDL. Sem contexto, as tabelas de negócio não retornam linhas.

Esse modelo permite provisionar barbearias sem executar um conjunto de migrações por unidade, mantendo transações e relatórios locais simples. O custo é compartilhar capacidade e exigir disciplina de escopo. Banco dedicado por tenant permanece uma opção futura para contratos que exijam isolamento físico, restauração individual ou capacidade dedicada; não está implementado.

A identidade é global; as permissões são locais. O proprietário de uma barbearia não é um administrador de plataforma. `is_superuser` e `is_staff` habilitam o cargo de **superadmin**, com login global separado e acesso delegado explícito a cada tenant. A API global exige esse cargo; não existe cadastro público de barbearias. Veja [superadmin](superadmin.md).

```mermaid
flowchart LR
    F[Flutter] --> A[API Django REST]
    W[WhatsApp oficial] --> H[Webhook por tenant]
    A --> S[Autenticação + vínculo + contexto]
    H --> V[Assinatura + número + contexto]
    S --> D[Serviços de domínio]
    V --> D
    D --> P[(PostgreSQL: RLS + constraints)]
    P --> O[Outbox por tenant]
    O --> K[Worker com contexto e credenciais locais]
    K --> W
    A --> R[(Redis: throttles)]
```

## Modelo de dados e responsabilidades

| Entidade | Escopo | Responsabilidade |
| --- | --- | --- |
| `User` | Global | Identidade/email único e senha Argon2; superadmin global é separado dos papéis de membership |
| `Tenant` | Diretório global restrito ao servidor | Nome, slug, fuso IANA, atividade, número WhatsApp e referência aos segredos |
| `Membership` | Tenant | Usuário + barbearia + papel admin/employee + atividade; um vínculo por usuário/unidade |
| `AccessToken` | Localizador global por hash aleatório | Sessão vinculada a usuário, tenant e membership coerentes por FK composta |
| `PlatformSession`, `PlatformTenantAccess` | Global, controle privilegiado | Sessão global de superadmin e delegações temporárias vinculadas a um tenant; não removem RLS |
| `PlatformAuditEvent` | Global, somente superadmin | Ator real, ações globais e mutações delegadas; runtime sem UPDATE/DELETE |
| `LoginWindow` | Global, somente chaves opacas | Contenção de tentativas por identidade/IP, inclusive entre tenants |
| `Invitation` | Tenant | Convite de uso único com hash, papel definido pelo admin e validade |
| `Professional` | Tenant | Perfil profissional ligado ao membership local |
| `Service`, `ProfessionalService` | Tenant | Catálogo/preço/duração e habilitações locais |
| `Customer` | Tenant | Nome/telefone; telefone único dentro da unidade, sem compartilhar cadastro entre negócios |
| `WorkingHour` | Tenant | Turnos semanais do profissional, incluindo pausas entre turnos |
| `CalendarEntry` | Tenant | Reservas e bloqueios na mesma tabela, snapshots e restrição de sobreposição |
| `IdempotencyRecord` | Tenant | Resposta de confirmação associada ao usuário/chave/fingerprint |
| `AuditEvent` | Tenant | Autor pelo vínculo local, operação e mudanças mínimas; sem senha/token/conversa |
| `Conversation`, `IncomingMessage` | Tenant | Estado do atendimento e deduplicação, inclusive quando o telefone/ID externo se repete em outra unidade |
| `Outbox` | Tenant | Mensagem persistente, tentativas, próxima execução e resultado |

`core/models.py` define persistência; `tenancy.py` define o contexto, manager e base de modelos; `auth.py` valida sessões; `serializers.py` valida o contrato; `scheduling.py` concentra as operações transacionais compartilhadas por REST e WhatsApp. `views.py` aplica escopo de agenda/perfil. `whatsapp.py` adapta o protocolo à máquina de estados. Comandos operacionais provisionam tenants, configuram referências e processam tarefas. Não há microsserviços ou repositórios artificiais sobre o ORM.

Os índices de agenda começam pelo tenant. Unicidades de telefone, mensagem externa, conversa, outbox e idempotência incluem o tenant. FKs compostas cobrem profissional/vínculo, habilitações, expedientes, cliente/serviço/profissional/autor da reserva e auditoria. A migração `0002_tenant_database_boundaries.py` instala essas constraints e políticas RLS.

## Resolução e ciclo de vida do contexto

- Login recebe `tenant` (slug), email e senha. A identidade e o vínculo ativo são conferidos no servidor; a resposta genérica não revela se tenant/email/vínculo existem.
- A sessão recebe um tenant imutável. Bearer autentica o localizador por hash, verifica identidade, validade, tenant/vínculo ativos e hash de sessão da senha; só então ativa o contexto.
- O cliente não informa tenant em payloads de negócio. Headers `X-Tenant-ID` e `X-Tenant` são rejeitados. Alterar uma URL/UUID não permite trocar de unidade.
- Cada chamada `/api/` usa transação e `set_config('app.tenant_id', ..., true)`: configuração **local à transação**, sem vazar para a próxima conexão reutilizada. `ContextVar` mantém o contexto da tarefa; `finally` restaura o anterior, inclusive em falhas.
- RLS usa `tenant_id::text = current_setting('app.tenant_id', true)` em leitura e escrita. Managers acrescentam o filtro explicitamente e negam operação sem contexto. A proteção é testada também com consultas deliberadamente `unscoped` sob papel sem privilégios.
- Webhook resolve o slug da rota, verifica o segredo e número daquela unidade e usa seu contexto. O slug identifica a unidade, mas **não autentica** a mensagem; a assinatura é obrigatória.
- Workers e limpeza enumeram o diretório global apenas como tarefas internas, abrindo um contexto transacional por tenant. As credenciais e filas nunca são reaproveitadas de outro tenant.
- Em produção, a API retorna 503 se a verificação do papel de banco ou das políticas RLS falhar. `check --deploy` também verifica esses requisitos. Em desenvolvimento, os testes de RLS usam explicitamente outro papel para não confundir acesso de superuser com isolamento real.

RLS protege contra consultas sem filtro sob a credencial runtime. Não protege contra comprometimento do migrador, do processo da API ou execução arbitrária de SQL com capacidade de alterar o contexto. Por isso, também exigimos ORM/SQL parametrizado, segredos externos e separação das credenciais. `unscoped` é uma escape hatch administrativa explícita; handlers só a usam como queryset vazio durante geração de schema, e nunca para ler registros.

## Autorização e identidade

Admin gerencia somente sua barbearia. Funcionário lê/cria/cancela somente na própria agenda; transferências são exclusivas do admin e permanecem no mesmo tenant. Querysets ocultam objetos não autorizados com 404; o domínio revalida permissão em mutações. Autorização nunca depende de esconder botões no Flutter.

Uma pessoa pode ser admin em A e funcionário em B. Desativar seu vínculo em A mantém B funcionando. A senha pertence à identidade global: trocá-la invalida sessões em todas as unidades, inclusive quando alterada por comando administrativo. Não existe endpoint para um dono redefinir a senha global de outro usuário.

O ingresso na equipe usa convite: admin escolhe email/papel, recebe token de uso único e compartilha por canal seguro. O servidor guarda somente o hash. Identidade existente deve provar sua senha atual ao aceitar; identidade nova define senha validada. Envio automático de email/verificação de caixa postal ainda não existe. Isso evita que um admin tome uma identidade usada em outra unidade, mas exige cuidado humano ao entregar convites.

## Agenda e concorrência

A exclusão GiST cobre `(tenant, profissional, [início,fim))`. Reserva e bloqueio compartilham `CalendarEntry`, evitando a condição de corrida entre tabelas separadas. Só cancelamento libera o intervalo; conclusão/falta preservam o histórico. Intervalos adjacentes são válidos.

`create_booking` adquire advisory lock da intenção idempotente e locks de profissional/catálogo, revalida expediente, pausa, habilitação, atividade, duração e sobreposição. Preço/duração/nome do serviço são snapshots definidos no servidor. Confirmação, idempotência, auditoria e outbox são gravadas na mesma transação. A consulta de disponibilidade não segura horário.

Transferências travam reserva e profissionais em ordem determinística, usam a duração original e registram antes/depois. Conflito reverte a operação inteira. Alterar expediente/fuso não move reservas existentes; administração deve revisar reservas afetadas. O fuso pertence a cada tenant; os instantes são persistidos com timezone. Disponibilidade carrega apenas um dia e não retorna PII dos clientes.

## Segurança implementada e limites

| Área | Evidência no código | Limite / operação necessária |
| --- | --- | --- |
| Autenticação | Argon2, validadores Django, tokens aleatórios de 48 bytes com hash, TTL 12h, até cinco sessões por vínculo | MFA e recuperação por email ainda não implementados |
| Autorização/IDOR | Managers, querysets, domínio, FKs compostas e RLS | Conta admin comprometida continua capaz de alterar sua unidade |
| Brute force | Contadores persistentes com locks por email/IP, mensagens genéricas e limites DRF | Login compartilhado entre tenants usa limite global da identidade para conter tentativas distribuídas |
| Tráfego e memória | Payload de webhook até 256 KiB, paginação, horizonte de 90 dias, consultas até 31 dias | DRF não é defesa suficiente contra DDoS; configurar borda e alertas |
| SQL injection | ORM e parâmetros para SQL; identificadores operacionais escapados por `psycopg.sql` | Nenhum endpoint aceita SQL ou URL arbitrária |
| CSRF/CORS | Bearer sem cookie de autenticação, CORS por lista explícita, produção exige HTTPS | Se adotar sessão por cookie, implementar CSRF específico; webhook tem isenção apenas por usar HMAC |
| Webhook | HMAC sobre corpo bruto, comparação constante, número local, deduplicação e rejeição de mensagens antigas | Segredos Meta por referência no ambiente; requer rotação e gestão de acesso |
| SSRF | Host Graph fixo, versão/ID validados, TLS, timeout, sem redirects | Provedor real ainda deve ser homologado |
| Privacidade | `no-store`, auditoria mínima e limpeza de conteúdo efêmero | Criptografia em repouso/backups e política LGPD dependem da infraestrutura/processo |
| Transporte/configuração | Produção recusa secret ausente/curto/placeholder, wildcard de hosts, banco sem `verify-full`, Redis sem `rediss://` e CORS HTTP | Proxy, certificados, DNS e segredos precisam ser provisionados |
| Runtime | Container sem root, sem capabilities, filesystem read-only, papel DB distinto sem bypass e audit sem UPDATE/DELETE | Credencial de migração é privilegiada e deve existir apenas no release/operador |

Não há uploads, execução de comandos, resolução de caminhos ou fetch de URLs fornecidas por usuário. Os tokens não devem ser persistidos em `SharedPreferences`, URLs ou logs. Throttles DRF compartilham Redis; a contenção de login é adicional e atômica no banco. `REMOTE_ADDR` é usado sem confiar em `X-Forwarded-For` do cliente; atrás de proxy, configurar limite por IP real na borda.

## WhatsApp, outbox e falhas

Cada tenant tem número e prefixo de segredos configurados exclusivamente por comando operacional. O banco guarda referências; valores ficam no gerenciador de segredos/ambiente. A API administrativa não permite escolher variáveis arbitrárias do servidor.

O webhook é validado antes do processamento JSON e a conversa é bloqueada em transação. Confirmação revalida preço/duração e horário. Mensagens repetidas não criam outra reserva; entregas antigas não retrocedem a conversa. Menus textuais suportam até 20 serviços/profissionais; conversas expiram em 30 minutos. WhatsApp Flows não está implementado.

A outbox envia depois do commit da reserva, com `SKIP LOCKED`, limite por tenant, timeout e até cinco tentativas com backoff. Erros permanentes ficam para inspeção operacional. Falha de envio não cancela reserva. A entrega não é exatamente uma vez: queda após a Meta aceitar e antes do commit pode duplicar uma notificação, sem duplicar a reserva.

Mensagens de texto são limitadas à janela de atendimento, com corte conservador de 23h na fila. Lembretes fora da janela exigem templates e consentimento. Não há envio real nos testes, nem credenciais Meta configuradas nesta entrega. O worker mantém transação durante a chamada HTTP limitada por timeout; com volume maior, substituir por leases para reduzir tempo de transação.

## Implantação

1. Provisionar PostgreSQL 16+ e Redis com TLS, certificados confiáveis e rede privada. Banco/Redis nunca expostos publicamente. Usar segredos distintos por ambiente e credenciais Meta controladas por unidade.
2. DBA/migrador instala `btree_gist` e migrações. Runtime não é proprietário, não tem SUPERUSER, BYPASSRLS, CREATEDB, CREATEROLE ou DDL. `grant_runtime` concede uso das tabelas/sequences a um papel já criado e remove UPDATE/DELETE da auditoria. O Compose separa automaticamente esses papéis no primeiro volume local.
3. Produção usa `DJANGO_DEBUG=false`, hosts reais, CORS HTTPS e PostgreSQL `verify-full`. `TRUST_HTTPS_PROXY=true` somente quando um proxy confiável sobrescreve `X-Forwarded-Proto` e acesso direto ao backend é bloqueado. Configurar limite de corpo, conexões, taxa e tempos na borda.
4. Executar migrações como etapa única de release e depois `python manage.py check --deploy --fail-level WARNING` **com a credencial runtime**. A API também rejeita execução com papel/políticas inadequados em produção. `/health/` é liveness; monitorar banco, Redis e outbox separadamente.
5. `provision_tenant` é somente operacional. Superadmin não usa seu token global nos endpoints de tenant; solicitar delegação temporária com motivo, sem atribuir vínculo fictício. A API `/api/v1/platform/` permite administração por superadmin, com sessão separada, auditoria global e delegação temporária para dados de uma unidade. Não há cadastro público de barbearias nem painel Flutter conectado.
6. Iniciar Gunicorn e worker supervisionado. Monitorar 401/403/429/5xx, falhas por tenant, idade da outbox e `failed_at`. Logs não devem registrar Bearer, senhas, telefone ou corpo de mensagens. Rever também os logs do proxy/provedor.
7. Rodar `cleanup_private_data` diariamente: sessões expiradas, buckets de login antigos, conversas após um dia, convites expirados após sete dias, IDs recebidos após 14 dias; apagar conteúdo/destinatário de outboxes concluídas/falhas após sete dias. Reservas e auditoria permanecem. A barreira de idade do webhook continua impedindo replay após expirar a deduplicação.
8. Definir retenção, base legal, consentimento e atendimento LGPD **por tenant**. Não há deleção irrestrita de históricos via API. Exportação/anonimização exige processo autenticado e política aprovada; backups devem respeitar o ciclo de retenção.
9. Backups criptografados, recuperação point-in-time quando disponível e restore testado. Neste modelo, restore isolado de um tenant exige procedimento lógico específico; um restore físico completo afeta todas as unidades. Homologar antes de dados reais.
10. Dependências têm versões e hashes. A CI testa PostgreSQL real, RLS com papel sem privilégios, concorrência, contratos e vulnerabilidades publicadas. Atualizações passam por PR/testes; não ignorar alertas para manter a pipeline verde.

## Qualidade, riscos e evolução

Testes cobrem sessões, convites e senha global; isolamento de leituras/mutações/relatórios/auditoria; referência cruzada em payload e SQL; papéis diferentes por unidade; RLS sem contexto e ao reutilizar conexão; fuso, clientes e idempotência independentes; concorrência de reservas; transferência; webhook; credenciais de saída e limpeza por tenant. Os testes de Meta usam mocks. Não há evidência de homologação com o número real, teste de carga, restore ou integração Flutter em dispositivo.

| Prioridade | Problema / trabalho restante | Impacto | Esforço | Recomendação |
| --- | --- | --- | --- | --- |
| Crítica | Implantação final ainda não homologada | Pode invalidar garantias de transporte/isolamento se usar credenciais erradas | Médio | Validar release com papel runtime, TLS, borda e restore |
| Alta | Flutter continua local | Usuário ainda opera dados demonstrativos | Médio | Integrar cliente HTTP, sessão segura e estados 401/409 |
| Alta | Meta simulada | Fluxo real/número/templates ainda não comprovados | Médio | Homologar por tenant com sandbox/número autorizado |
| Alta | Sem MFA/recuperação por email | Menor resistência a tomada/perda de conta | Médio | MFA de admin e recuperação com tokens curtos auditados |
| Alta | LGPD/consentimento/retensão por negócio não aprovados | Processo de dados reais incompleto | Médio | Aprovar política e implementar exportação/anonimização |
| Média | Capacidade compartilhada e quotas simples | Um tenant intenso pode pressionar os demais | Médio | Métricas por tenant, limites por plano e filas com fairness |
| Média | Worker mantém transação durante HTTP | Ocupa conexão durante timeout | Médio | Adotar lease/claim com expiração após medir volume |

Curto prazo: integrar Flutter, homologar tenants e Meta, validar configuração/backup. Médio prazo: MFA, entrega segura de convites, recuperação, métricas/limites por tenant e política LGPD. Longo prazo: templates de lembretes, leases de fila, restore individual e bancos dedicados para casos que exijam isolamento físico.

Avaliação interna, limitada à evidência desta entrega: arquitetura **8/10** (camadas e isolamento em profundidade, ainda um app Django único); segurança **8/10** (RLS/FKs/sessões testados, faltam MFA e homologação operacional); testabilidade **8/10** (concorrência/RLS reais e I/O isolado, faltam carga e integração com provedores). Essas notas não constituem certificação de produção.

Cinco próximos ganhos de qualidade com esforço contido: executar checks com papel runtime no release; criar alertas de outbox/abuso por tenant; automatizar a limpeza diária; manter lock/auditoria de dependências na CI; testar uma restauração antes de cadastrar clientes reais.

## Integração com Flutter

1. Login precisa de slug da barbearia (digitado ou definido por configuração/link), email e senha. Substituir `DemoAuth` por login/me, exibindo `user.membership` e `/business/`.
2. Em mobile, usar Keychain/Keystore por biblioteca mantida. Em web, preferir token em memória e novo login ao recarregar; não usar a preferência de tema para guardar credenciais.
3. Substituir `Schedule` por HTTP. Não enviar `tenant_id`: ele vem da sessão. Reutilizar UUID por intenção após timeout; recarregar disponibilidade em 409 e limpar sessão em 401.
4. Usar snapshots e fuso retornados pela API, sem tomar listas fixas/papel local como autoridade. Recarregar agenda ao retomar o app e após mutações. WebSocket não está implementado.
5. Testar troca de unidade com novo login, papéis distintos, logout/revogação e rejeição de objetos da unidade anterior. Esta entrega mantém o protótipo Flutter sem alterações de fluxo.


A administração global é detalhada em [Superadmin](superadmin.md). A delegação não ativa BYPASSRLS: o contexto verificado continua limitado a um tenant; autor global é registrado separadamente do membership local.
