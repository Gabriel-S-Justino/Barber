# Barbearia — primeira versão Flutter

Painel responsivo para **uma barbearia**, usado pela gestão e pelos profissionais. O cliente não precisa instalar aplicativo: o fluxo final será iniciado no WhatsApp.

## O que esta versão faz

- Temas claro e escuro com dourado, botão de sol/lua no login e no painel, logos específicas e preferência salva no dispositivo. A troca alcança agenda, navegação, serviços, equipe, calendário e diálogos sem reiniciar a sessão. Tokens e contrastes em `docs/visual-identity.md`.

- Tela inicial de login responsiva, validação, mostrar/ocultar senha e saída do painel. Acesso **somente demonstrativo** com `demo@barbearia.app` / `demo1234`; não representa autenticação nem controle de acesso. Credenciais não são transmitidas ou persistidas. Sair reinicia o estado demonstrativo da agenda.
- Agenda por data e profissional, cancelamento com confirmação e indicadores dos agendamentos filtrados.
- Catálogo demonstrativo de três profissionais e três serviços.
- Simulação do fluxo de WhatsApp: nome → serviço → data → horário → profissional disponível → confirmação.
- Disponibilidade em intervalos de 15 minutos, levando em conta a duração completa do serviço; segunda a sábado, 09h–19h.
- Bloqueio local de sobreposição e confirmação idempotente dentro da sessão.

**Limites:** dados em memória, perdidos ao recarregar; não há login, persistência, sincronização entre dispositivos ou conexão com WhatsApp. Equipe, preços e expediente são exemplos fixos. A agenda mostrada é interna ao app, sem integração com Google Calendar. Não usar com dados reais antes de implementar o backend e o controle de acesso.

## Executar

Com Flutter estável instalado:

```bash
flutter pub get
flutter run -d chrome
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

Validação com Flutter 3.50.4 / Dart 3.14.4: testes de regras de agenda, entrada/saída, validação de credenciais demonstrativas, visibilidade de senha e layout móvel/desktop. O SDK indica descontinuação do import `package:flutter/material.dart`; a migração para `material_ui` permanece pendente. Android/iOS têm os projetos gerados, mas não foram compilados nem testados em dispositivo.

Neste workspace, o SDK está em `/workspace/tools/flutter` e o cache de pacotes deve ficar em um diretório gravável:

```bash
export PUB_CACHE=/workspace/tools/pub-cache
export PATH=/workspace/tools/flutter/bin:$PATH
```

## Arquitetura atual

### Perfis de acesso (protótipo local)

| Recurso | Admin (dono/TI) | Funcionário (barbeiro) |
| --- | --- | --- |
| Consultar agenda | Todos os profissionais | Apenas a própria |
| Criar e cancelar reservas | Qualquer profissional | Apenas o próprio |
| Transferir reservas entre funcionários | Sim, se o destino estiver disponível | Não |
| Consultar equipe e filtrar profissional | Sim | Não |
| Resumo financeiro de reservas | Sim | Não |
| Consultar catálogo e preços | Sim | Sim |

Para transferir: entre como admin, abra o menu **Ações do agendamento** (três pontos), selecione **Transferir agendamento**, escolha um funcionário disponível e confirme. A transferência mantém cliente, identificador, data, horário, serviço e preço. Só é permitida para reservas confirmadas e futuras, considera a duração completa e revalida a disponibilidade ao confirmar. Em conflito, mantém o funcionário original. Não envia mensagens de WhatsApp nesta demonstração. Na API futura, executar a transferência em transação com a mesma restrição de não sobreposição e registrar autor/antes/depois em auditoria.

`AppUser` representa a identidade e o vínculo com o profissional. `AuthorizedSchedule` aplica a política nas leituras e nas operações, inclusive contra chamadas diretas fora da tela. Não existe cadastro ou alteração de papéis pelo funcionário. Equipe e catálogo continuam sendo somente de consulta para ambos os perfis nesta versão; seus cadastros administrativos ainda não foram implementados.

Contas públicas de demonstração: `admin@barbearia.app` (ou o alias anterior `demo@barbearia.app`), `rafael@barbearia.app`, `lucas@barbearia.app` e `andre@barbearia.app`. Senha de teste para todas: `demo1234`. Cada funcionário é vinculado ao profissional correspondente.

**Não é uma barreira de segurança em produção:** papéis e dados ainda estão no cliente, sem autenticação real. Ao adicionar a API, obter identidade de sessão validada no servidor, carregar papel/vínculo no banco e aplicar a política em cada consulta e mutação. Nunca aceitar o papel ou profissional do payload como prova de autorização. O frontend continua apenas como apresentação das permissões.

`lib/domain/scheduling.dart`: entidades e regras de disponibilidade independentes dos widgets; relógio injetável para testes. `lib/main.dart`: painel e diálogo demonstrativo. O estado é local e não constitui controle de concorrência distribuído. O frontend não deve ser a autoridade sobre preço, duração, permissões ou reserva em produção.

## Fluxo de produção proposto

1. Cliente envia mensagem ao número comercial conectado à API oficial WhatsApp Business Platform.
2. Backend recebe webhook autenticado e deduplica pelo identificador da mensagem.
3. Uma máquina de estados mantém a conversa do cliente: serviço → data → hora → profissional → resumo → confirmação. Usar listas/botões ou WhatsApp Flows conforme suporte e configuração da conta.
4. Backend consulta disponibilidade no fuso da barbearia. Todas as escolhas recebidas são validadas novamente no servidor.
5. Ao confirmar, uma transação grava a reserva, a chave de idempotência e um evento de saída; uma restrição de banco impede intervalos sobrepostos por profissional.
6. Após commit, um worker envia a confirmação. Falha no envio não desfaz a reserva; reenvio controlado evita duplicidade de mensagem. Em conflito, oferecer novos horários sem confirmar a reserva.
7. Flutter consulta a mesma API e recebe atualizações da agenda.

Proposta: Flutter → API de agendamentos → PostgreSQL; WhatsApp → webhook → máquina de estados → mesma API. Usar outbox para confirmação e lembretes. Tokens e segredos da Meta ficam exclusivamente no servidor. Provisionamento de conta Meta, número, templates aprovados e credenciais ainda é necessário; custos e regras de mensagens dependem da conta/provedor.

## Banco e concorrência

Modelar profissionais, serviços, habilitações profissional/serviço, clientes, expedientes, pausas, bloqueios, agendamentos, sessões de conversa, mensagens recebidas e outbox. Snapshot de preço e duração no agendamento preserva histórico quando o catálogo muda. Instantes em `timestamptz`, fuso IANA da barbearia configurável. Uma exclusão GiST em PostgreSQL sobre `(professional_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)` para reservas ativas evita sobreposições inclusive entre duas requisições simultâneas. Requer `btree_gist`; criar migração e teste de concorrência antes de conectar clientes reais. Incluir FKs, `ends_at > starts_at`, unicidade de idempotência e índices de profissional/data. Nunca usar apenas “consultar e depois inserir”.

## Segurança e QA antes de produção

- Autenticação, papéis gestor/profissional e autorização por agendamento no servidor; profissional vê somente agenda autorizada.
- Verificar assinatura do webhook com biblioteca estabelecida, proteger challenge de verificação, limitar requisições e tamanho do payload.
- Consultas parametrizadas, validação de IDs e transições da conversa, HTTPS, segredos no ambiente servidor e logs sem telefone/conteúdo sensível.
- Política de privacidade, retenção e exclusão de dados conforme LGPD; backups testados.
- Testes de duas confirmações simultâneas, webhook repetido e fora de ordem, falha de envio após commit, autorização, pausas, feriados e fuso horário.

## Cinco próximos ganhos prioritários

1. Adicionar repositório persistente e migrações com restrição de sobreposição (crítica).
2. Implementar autenticação e autorização por profissional (crítica).
3. Conectar webhook oficial com deduplicação e outbox (alta).
4. Tornar equipe, serviços, expediente e pausas configuráveis (alta).
5. Separar telas em arquivos próprios e adicionar testes completos de confirmação/cancelamento (média).

Curto prazo: validar fluxo com a barbearia e cadastrar regras reais. Médio prazo: backend, login e integração Meta em ambiente de testes. Longo prazo: lembretes, relatórios, faltas e pagamentos se houver demanda. Escopo de produção ainda exige essas entregas; esta versão é um protótipo funcional local.
