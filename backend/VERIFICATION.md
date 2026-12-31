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

Não foram homologados: Meta/número real, envio de mensagens reais, TLS/infraestrutura de produção, restore de backups, carga ou integração Flutter. Consulte os requisitos e riscos em [arquitetura e operação](../docs/backend.md).

## Validação do cargo superadmin

- Suíte completa ampliada para **115 testes aprovados**; cobertura de instruções do módulo `core`: **93%** (mesmas exclusões acima).
- Testados login global, tokens de plataforma/delegação/tenant distintos, isolamento RLS sob papel sem privilégios, auditoria nos dois escopos, suspensão e reativação, revogação, convites de dono e rejeição de promoção via HTTP.
- Teste em conexões concorrentes confirma que dois superadmins não conseguem desativar um ao outro e deixar a plataforma sem conta administrativa ativa.
- Migração 0004, grants de auditoria global e OpenAPI verificados; não foram criadas contas privilegiadas reais nem usadas credenciais padrão para disponibilizar esse cargo.
- O painel Flutter continua demonstrativo; esta validação cobre o backend e a API. Veja [Superadmin](../docs/superadmin.md).
