# Integração Flutter + Django REST + Django Admin

O fluxo principal do Flutter usa a API e o banco PostgreSQL. A demonstração antiga foi isolada em `lib/demo/` para preservar testes de regressão; não é a tela inicial nem uma alternativa automática de autenticação. As credenciais públicas antigas não dão acesso ao backend.

## Acessos

- **Equipe:** identificador da barbearia, email e senha; dados e permissões vêm do membership retornado pelo servidor.
- **Superadmin:** opção própria na tela de entrada. Gerencia barbearias, usuários e auditoria global; acessa uma unidade por delegação temporária com justificativa.
- **Convites:** “Tenho um convite” aceita o código criado pelo admin/superadmin. Senha de identidade existente é preservada e deve ser comprovada.
- **Django Admin:** `/admin/`, somente superadmins ativos. Donos/TI de uma barbearia e funcionários não entram nesse console, mesmo com `is_staff` isolado.

## Recursos conectados

Agenda por dia/profissional, disponibilidade, confirmação idempotente, cancelamento, conclusão, falta, bloqueios e transferências. Serviços podem ser criados/editados/inativados. Equipe permite editar perfil, habilitações e turnos. Clientes, vínculos/convites, auditoria e configuração de nome/fuso também usam o servidor. O resumo financeiro é solicitado apenas por admin/superadmin, nunca por funcionário.

O painel global permite criar unidade com convite do dono, editar nome/fuso, suspender/reativar, bloquear/reativar identidades e consultar auditoria. Credenciais de WhatsApp continuam sendo configuradas por operação controlada; não são exibidas nos painéis.

A agenda é consultada novamente a cada 30 segundos quando está visível e ao retomar o aplicativo. Isso permite acompanhar reservas do WhatsApp sem confundir disponibilidade com um bloqueio de horário; a confirmação sempre é revalidada no servidor.

A troca de tema e as logos existentes foram preservadas. Calendários e componentes padrão do app usam português do Brasil; datas da agenda seguem o fuso da barbearia, inclusive quando o dispositivo está em outro fuso.

## Sessão e segurança no Flutter

Tokens ficam **somente em memória**, inclusive no mobile. Recarregar/fechar o aplicativo exige novo login. `SharedPreferences` guarda apenas a preferência de tema. Não há credenciais/tokens gravados em URL, log ou arquivo pelo aplicativo.

O cliente HTTP aceita HTTPS; para desenvolvimento aceita HTTP em loopback (`localhost`, `127.0.0.1`, `::1`) e no endereço do emulador Android apenas em debug. Redirecionamentos não são seguidos. URLs de paginação precisam permanecer na origem e no caminho configurado da API; não recebem bearer fora desse escopo.

Em 401, o app limpa o escopo inválido e fecha seus diálogos. Se expirar uma delegação, volta à plataforma, cuja sessão continua sendo validada pelo servidor. Respostas atrasadas não substituem uma unidade selecionada mais recentemente. Erros de disponibilidade/validação são exibidos com possibilidade de tentar novamente, sem imprimir respostas internas do servidor.

Ao confirmar reserva, o formulário congela uma intenção com UUID. Timeout/erro ambíguo permite repetir **o mesmo payload e a mesma chave**, sem criar uma segunda reserva. Em 409, recarrega disponibilidade. Fechar uma tela após falha de conexão não significa que uma reserva confirmada foi cancelada. O backend permanece como autoridade de preço, duração, permissões e conflitos.

## Console Python

O Django Admin usa cookies HttpOnly, SameSite, CSRF e sessão de uma hora, com senha validada e limitação persistente de tentativas de login. O cookie do console **não autentica a API JSON**; os dois mecanismos permanecem separados.

O superadmin pode editar nome/fuso/atividade de unidades e atividade de usuários. Essas operações reutilizam os serviços da API para auditoria e revogação. Criar outros superadmins permanece uma operação CLI; flags e hashes de senha não são campos editáveis/expostos no console. Não é possível desativar a própria conta.

A seleção de barbearia é feita em `/admin/select-tenant/`, por POST com CSRF e motivo, com duração de 15 minutos. Dados de negócio são apresentados **somente para consulta**, filtrados por tenant e RLS. Sem seleção válida, essas listas ficam vazias. Reservas, preços de reservas e vínculos não são alterados por CRUD direto: as operações de negócio passam pelo Flutter/API e suas regras transacionais.

Auditorias global e local registram seleção e operações. Tokens, sessões brutas, convites e segredos não são registrados no Django Admin. Alteração de senha, bloqueio ou remoção das flags de privilégio invalida cookies e tokens por uma versão de autenticação vinculada ao hash padrão de sessão Django. Reativar alguém não torna válido um cookie antigo.

## Executar

1. Configure PostgreSQL/Redis/segredos conforme [backend](../backend/README.md).
2. Aplique as migrações, inclusive `0005_user_auth_version`, e atualize os grants:

```bash
cd backend
python manage.py migrate
python manage.py grant_runtime --role barber_app
python manage.py collectstatic --noinput
python manage.py createsuperuser
```

A migração de versão de autenticação invalida sessões anteriores: é esperado fazer novo login. O Compose aplica migrations/grants e a imagem coleta os arquivos estáticos do Admin no build.

3. Para Flutter web em desenvolvimento, API em `http://127.0.0.1:9000` e frontend fixo em `http://localhost:3000`:

```bash
# No ambiente Django: CORS_ALLOWED_ORIGINS=http://localhost:3000,http://127.0.0.1:3000
flutter pub get
flutter run -d chrome --web-port 3000 \
  --dart-define=API_BASE_URL=http://127.0.0.1:9000/api/v1/
```

4. Para produção web, prefira a mesma origem: `/` serve `build/web`, `/api/`, `/admin/` e `/static/` vão para Django/WhiteNoise por proxy confiável com TLS. Sem `API_BASE_URL`, o build web usa `/api/v1/` da própria origem. Se separar domínios, configure URL HTTPS e CORS explícito:

```bash
flutter build web --no-web-resources-cdn \
  --dart-define=API_BASE_URL=https://api.seu-dominio.com/api/v1/
```

5. Android/iOS requerem `API_BASE_URL` HTTPS acessível pelo dispositivo. Android recebeu permissão INTERNET no manifest principal; não foi adicionada liberação de tráfego HTTP em produção. Builds em dispositivos reais ainda precisam ser homologados.

## Prévia integrada no Cloud

`tools/serve_workspace.py` serve Flutter e encaminha os caminhos Django na mesma origem. É um servidor de desenvolvimento, não um proxy de produção. Ele lê `backend/.env.local` (ignorado pelo Git) com conexão/credencial runtime, inicia Gunicorn local e encaminha somente os caminhos de API, Admin e estáticos.

```bash
backend/.venv/bin/python tools/serve_workspace.py --port 3000
```

A conexão do arquivo local precisa alcançar o PostgreSQL deste workspace. A credencial de migração não deve ser usada pelo Gunicorn. O servidor de prévia não grava bodies, cookies ou tokens em access logs.

No workspace desta entrega, foi preparado um tenant fictício `barber-local`, com contas locais de QA e senhas aleatórias. O arquivo privado `.local-access.md` contém os acessos e **não é versionado**. Não há seed automático nem conta padrão no produto/ambiente de produção.

## Verificação e limites

A suíte inclui testes HTTP/estado/widgets Flutter para login, permissões, tema, 401, delegação, paginação segura e repetição de confirmação. O backend cobre cookies/CSRF, console exclusivo de superadmins, isolamento de seleção, leitura sob papel sem privilégios e revogação após bloquear/reativar. O teste de navegador usa a API e o PostgreSQL reais.

WhatsApp oficial está implementado no backend, mas homologação com número/segredos Meta, templates, envio real, infraestrutura TLS de produção, carga, restore de backup e dispositivos móveis permanecem dependentes dos ambientes finais. A simulação de WhatsApp antiga não aparece no fluxo integrado.
