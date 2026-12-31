# Barber — Flutter e Django REST multi-tenant

Aplicação de gestão de barbearias, com agenda interna e atendimento do cliente pelo WhatsApp.

## Backend

[`backend/`](backend/README.md) contém a API Python/Django REST com PostgreSQL:

- Multi-tenancy desde o modelo: barbearias isoladas por contexto obrigatório, Row-Level Security e FKs compostas.
- Superadmin global para unidades, usuários e auditoria, com delegação temporária auditada; [documentação](docs/superadmin.md).
- Identidade global e vínculos por barbearia: a mesma pessoa pode ter papéis diferentes em cada unidade.
- Login com tokens revogáveis, senha Argon2, proteção contra tentativas excessivas, convites e autorização no servidor.
- Serviços, profissionais, habilitações, expediente, pausas, bloqueios, clientes, reservas e relatórios locais.
- Idempotência, proteção de banco contra sobreposição e transferências entre funcionários auditadas.
- Webhook oficial assinado, conversa persistente e outbox/credenciais separadas por tenant.
- Docker com credenciais de migração/runtime distintas, testes PostgreSQL e CI de segurança.

[Executar e consultar a API](backend/README.md) · [Arquitetura, decisões, segurança e implantação](docs/backend.md) · [OpenAPI](backend/openapi.yaml)

**Integração pendente:** o Flutter atual ainda usa o protótipo local abaixo. Criar o backend não substitui suas contas/agenda demonstrativas. WhatsApp real exige configuração e homologação da conta Meta; os testes não enviam mensagens reais.

## Frontend Flutter demonstrativo

Painel responsivo para gestão e profissionais, com temas claro/escuro em preto, branco e dourado, logos transparentes e preferência de tema salva no dispositivo. [Identidade visual](docs/visual-identity.md).

A demonstração permite login, filtrar agenda por dia/profissional, criar/cancelar reservas, simular atendimento de WhatsApp e transferir reservas como admin. Funcionários só operam a própria agenda no protótipo. As regras locais são úteis para UX e testes; a API é a autoridade para dados reais.

Contas públicas de demonstração: `admin@barbearia.app` (alias `demo@barbearia.app`), `rafael@barbearia.app`, `lucas@barbearia.app`, `andre@barbearia.app`. Senha de todas: `demo1234`. **Essas contas não são provisionadas no backend.**

A agenda demonstrativa é perdida ao sair/recarregar. Serviços, equipe e expediente são exemplos; não há sincronização com banco/WhatsApp/Google Calendar no Flutter. Não inserir dados reais nesse modo.

```bash
flutter pub get
flutter run -d chrome
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

Neste workspace, o SDK está em `/workspace/tools/flutter` e o cache em `/workspace/tools/pub-cache`. Validação anterior do frontend: Flutter 3.50.4 / Dart 3.14.4. Android/iOS têm projetos gerados, ainda sem validação em dispositivo. `lib/domain/scheduling.dart` concentra as regras demonstrativas; `lib/domain/access.dart` aplica permissões locais; o backend deverá substituir esse armazenamento/autenticação conforme o guia de integração.
