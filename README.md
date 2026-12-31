# Barber — Flutter + Django REST multi-tenant

Aplicação de gestão de barbearias com **Flutter conectado à API Python e PostgreSQL**, além de console Django Admin.

- Equipe: login por barbearia, agenda real, disponibilidade, confirmação, cancelamento, transferência e bloqueios.
- Admin da unidade: catálogo, equipe/expedientes, clientes, convites, acessos, resumo e auditoria.
- Superadmin: unidades, usuários, auditoria global e acesso temporário auditado a uma barbearia.
- Console Python em `/admin/`: exclusivo de superadmins, seleção temporária de unidade e consulta protegida por RLS.
- Temas claro/escuro em preto, branco e dourado, logos transparentes e componentes em português.
- Tokens Flutter em memória, sem senha padrão no backend; PostgreSQL com constraints e Row-Level Security.

[Integração e execução](docs/integration.md) · [Backend/API](backend/README.md) · [Arquitetura e segurança](docs/backend.md) · [Superadmin](docs/superadmin.md) · [OpenAPI](backend/openapi.yaml)

```bash
flutter pub get
flutter test
flutter build web --no-web-resources-cdn
```

O build web usa `/api/v1/` na mesma origem. Para API externa ou mobile, configure `--dart-define=API_BASE_URL=https://api.seu-dominio.com/api/v1/`. Veja o guia para desenvolvimento local e implantação com TLS.

A antiga demonstração em memória foi isolada em `lib/demo/` para regressão; não é a entrada do aplicativo nem autenticação alternativa. As contas públicas antigas não funcionam na API. A conexão real com o número WhatsApp depende das credenciais/homologação da Meta.

Neste Cloud, o SDK Flutter fica em `/workspace/tools/flutter`, com `PUB_CACHE=/workspace/tools/pub-cache`. Android/iOS ainda exigem homologação em dispositivos reais. A versão de Flutter usada no workspace sinaliza a futura migração de `material.dart` para `material_ui`; a análise atual mantém esses avisos informativos, sem suprimir erros/avisos de compilação.
