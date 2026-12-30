# Identidade visual — temas claro e escuro com dourado

## Tema global

`buildBrandTheme(brightness: ...)`, em `lib/ui/brand_theme.dart`, fornece os temas claro e escuro ao `MaterialApp`. As telas resolvem os tokens pela extensão `context.brandColors`. Login, agenda, equipe, serviços, menus, campos, navegação, calendário, diálogos de reserva, confirmação, cancelamento e transferência acompanham o tema selecionado. O login não possui mais um tema local azul. As cores fixas verdes e azuis das telas foram substituídas pelos tokens abaixo.

| Token | Hex | Uso |
| --- | --- | --- |
| background | `#0D0D0D` | Fundo da aplicação |
| sidebar | `#080808` | Navegação lateral |
| surface | `#181818` | Cartões e diálogos |
| surfaceRaised | `#242424` | Campos, menus e superfícies elevadas |
| gold | `#D7B566` | Botões, foco, ícones e destaques |
| goldSurface | `#302717` | Seleções e etiquetas |
| text | `#FAFAFA` | Títulos e texto principal |
| textMuted | `#BEBBB4` | Apoio e informações secundárias |
| line | `#3B3830` | Divisórias e bordas decorativas |
| outline | `#817765` | Contornos de controles |

Contraste calculado pela luminância sRGB: texto principal sobre cartão **17,01:1**; apoio sobre cartão **9,26:1**; texto preto sobre botão dourado **9,89:1**; dourado sobre cartão **9,04:1**; contorno de campo sobre superfície elevada **3,52:1**. Erros usam dourado claro, mensagem explícita e borda, preservando a paleta. Botões desabilitados possuem fundo e texto neutros distintos dos ativos.

Os painéis usam `Material` com borda e recorte para preservar seleção e feedback de toque das listas. O tema também define popup menus, chips, calendário, mensagens transitórias, seleção de texto e navegação inferior.

## Alternância e preferência

O botão de sol/lua fica na barra do login e no cabeçalho do painel. Os nomes acessíveis são “Ativar tema claro” e “Ativar tema escuro”. A troca é global e não altera a conta, os campos preenchidos, a tela atual ou a agenda em memória. O `ThemeControl` transmite apenas a ação e o modo aos controles; o estado de agendamento permanece na mesma árvore de widgets.

A preferência booleana `barber.dark_theme` é armazenada por `shared_preferences` no dispositivo. O aplicativo a lê antes de renderizar, mantendo escuro como padrão quando ainda não há escolha. Gravações são serializadas para preservar a última escolha em alternâncias rápidas. Se o armazenamento local estiver indisponível, a troca continua válida durante a sessão. Credenciais e agendamentos não são persistidos por esse mecanismo.

No modo claro, os fundos ficam brancos/marfim, os textos pretos e o dourado das ações é mais escuro para preservar contraste. Tokens principais do claro: fundo `#F7F5F0`, cartões `#FFFFFF`, campos `#F1EEE7`, textos `#181714`, apoio `#5E5A51`, dourado `#805B10`, seleção `#F1E6CD`. A tabela acima documenta os tokens do escuro.

## Logotipos

O usuário escolheu duas composições com tesoura, navalha, poste, pente e moldura ornamental. `assets/branding/logo-dark-transparent.png` contém a versão com fundo transparente, desenho branco e detalhes dourados; `assets/branding/logo-light-transparent.png` contém a versão com fundo transparente, desenho preto e tesoura dourada. Os assets foram materializados a partir das referências por edição assistida, preservando a composição; não representam garantia de equivalência byte a byte com os originais. As versões anteriores ficam fora dos assets empacotados.

Os PNGs possuem canal alfa de 0 a 255, incluindo fundos totalmente transparentes; não há retângulo preto ou branco atrás das marcas. `BarberLogo` seleciona o arquivo pela luminosidade do tema, sem filtros de cor, animações ou novas molduras. `BoxFit.contain` preserva a imagem inteira, com descrição semântica única.

## Tipografia e layout

Roboto é empacotada localmente nos pesos 400, 500 e 700, sem download de fontes. Licença em `assets/fonts/LICENSE.txt`. O login usa uma coluna de até 460 px; a agenda usa navegação lateral no desktop e inferior no celular. As telas e diálogos podem rolar em alturas reduzidas. Rótulos persistentes, nomes semânticos, foco dourado e áreas de toque de pelo menos 48 px são mantidos.

## Inicialização e validação

A página web e o manifesto usam fundo preto para evitar uma tela inicial azul ou branca. Os arquivos de inicialização de Android e iOS também foram configurados para fundo preto. A validação executada aqui cobre Flutter e web; compilações nativas de Android/iOS ainda dependem dos ambientes correspondentes.
