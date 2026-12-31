# Evidências de verificação

Validação desta entrega no workspace Cloud:

- **91 testes Django aprovados** em PostgreSQL 17 real, incluindo concorrência entre conexões e RLS com papel não privilegiado.
- **91% de cobertura de instruções em `core`**, excluindo testes e migrações; não é cobertura de branches nem da infraestrutura/Flutter.
- `ruff check` e `ruff format --check`: aprovados.
- `makemigrations --check --dry-run`: sem alterações pendentes.
- OpenAPI gerada e validada por `spectacular --validate`.
- Auditoria `pip-audit` das dependências runtime: nenhuma vulnerabilidade conhecida identificada na consulta desta entrega. É uma consulta temporal, não garantia permanente.
- Imagem Docker construída com instalação por versões/hashes. No Cloud, a CA do proxy foi montada como segredo de build temporário, sem desabilitar TLS e sem incluí-la na imagem/repositório.
- PostgreSQL novo recebeu migrações e grants runtime. Na API em container: `current_user=barber_app`, `rolsuper=false`, `rolbypassrls=false`; consulta direta sem contexto a `core_service` retornou zero linhas.
- Teste HTTP com tenant/identidade fictícios: health, login, vínculo admin, criação de serviço, relatório, rejeição de header de troca de tenant, acesso anônimo negado e logout com revogação aprovados. Credenciais temporárias não foram incluídas no Git.

O workspace esgotou espaço ao iniciar múltiplos containers de QA juntos; a instalação foi verificada em etapas e apenas artefatos temporários desta tarefa foram removidos. Isso não alterou os requisitos da aplicação nem removeu dados do projeto. O ambiente de QA é local, com `DEBUG=true`; não é uma implantação de produção.

Não foram homologados: Meta/número real, envio de mensagens reais, TLS/infraestrutura de produção, restore de backups, carga ou dispositivos móveis reais. Consulte os requisitos e riscos em [arquitetura e operação](../docs/backend.md).

## Validação do cargo superadmin

- Suíte completa ampliada para **115 testes aprovados**; cobertura de instruções do módulo `core`: **93%** (mesmas exclusões acima).
- Testados login global, tokens de plataforma/delegação/tenant distintos, isolamento RLS sob papel sem privilégios, auditoria nos dois escopos, suspensão e reativação, revogação, convites de dono e rejeição de promoção via HTTP.
- Teste em conexões concorrentes confirma que dois superadmins não conseguem desativar um ao outro e deixar a plataforma sem conta administrativa ativa.
- Migração 0004, grants de auditoria global e OpenAPI verificados; não foram criadas contas privilegiadas reais nem usadas credenciais padrão para disponibilizar esse cargo.
- O painel Flutter continua demonstrativo; esta validação cobre o backend e a API. Veja [Superadmin](../docs/superadmin.md).

## Integração Flutter e Django Admin

- **127 testes backend aprovados**, com **93% de cobertura de instruções em `core`**, incluindo cookies, CSRF, seleção de tenant no Admin, RLS sob papel runtime e revogação após desativar/reativar ou remover/reconceder privilégio.
- **44 testes Flutter aprovados** (34 de regressão do protótipo isolado e 10 do fluxo real/cliente HTTP): login/role do servidor, dados da agenda, sessão em memória, tema, 401/delegação, paginação segura, rejeição de origem HTTP externa, confirmação idempotente após perda de resposta e fechamento de formulários após expiração.
- `flutter analyze --no-fatal-infos`: nenhum erro/aviso, mantendo apenas 21 informes de descontinuação de `material.dart` deste SDK. Build web sem CDN concluído.
- Teste de navegador com PostgreSQL e API reais: login, disponibilidade, criação, transferência persistida, cancelamento, tema, tela de 320px, superadmin, delegação e Django Admin com seleção/consulta aprovados sem `pageerror`. Os dados usados são fictícios e exclusivos do workspace.
- Dependências Python atualizadas com hashes para servir o console; `pip-audit` não identificou vulnerabilidades conhecidas na consulta desta entrega.
- Credenciais locais ficam em `.local-access.md`, ignorado pelo Git. Não há conta/senha automática no produto. A prévia integrada usa papel sem SUPERUSER/BYPASSRLS e lê segredos de arquivo local não versionado.
- Migração 0005 revoga cookies/tokens pela versão de autenticação; 0006 altera apenas metadados/nomes apresentados no console. Os templates são servidos por WhiteNoise/arquivos coletados.

Homologação Meta real, TLS e infraestrutura de produção, testes de carga/restore e builds em Android/iOS reais continuam fora da evidência desta validação local.
