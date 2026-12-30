# Identidade visual — preto, branco e dourado

## Tema global

`buildBrandTheme`, em `lib/ui/brand_theme.dart`, é aplicado no `MaterialApp`. Login, agenda, equipe, serviços, menus, campos, navegação, calendário, diálogos de reserva, confirmação, cancelamento e transferência usam o mesmo tema escuro. O login não possui mais um tema local azul. As cores fixas verdes e azuis das telas foram substituídas pelos tokens abaixo.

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

## Logotipo

O login mantém a composição escolhida pelo usuário: tesoura, navalha, poste, pente e moldura ornamental, em preto sobre branco. O arquivo `assets/branding/barbershop-emblem.png` foi materializado por edição assistida a partir da imagem visível na conversa, preservando a composição; não representa equivalência byte a byte com o arquivo original. O Flutter exibe somente a imagem, completa, centralizada e estática, sem acrescentar moldura ou inscrições. O fundo branco da imagem é preservado para manter o contraste no tema escuro.

## Tipografia e layout

Roboto é empacotada localmente nos pesos 400, 500 e 700, sem download de fontes. Licença em `assets/fonts/LICENSE.txt`. O login usa uma coluna de até 460 px; a agenda usa navegação lateral no desktop e inferior no celular. As telas e diálogos podem rolar em alturas reduzidas. Rótulos persistentes, nomes semânticos, foco dourado e áreas de toque de pelo menos 48 px são mantidos.

## Inicialização e validação

A página web e o manifesto usam fundo preto para evitar uma tela inicial azul ou branca. Os arquivos de inicialização de Android e iOS também foram configurados para fundo preto. A validação executada aqui cobre Flutter e web; compilações nativas de Android/iOS ainda dependem dos ambientes correspondentes.
