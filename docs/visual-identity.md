# Identidade visual — login BARBER

Marca provisória **BARBER**, com tesoura e faixa tipográfica integradas, inspirada na referência fornecida. O asset transparente está em `assets/branding/barber-logo.png`. A geração usa uma composição própria e não reproduz o arquivo de referência. Nome sujeito à definição da barbearia; não representa verificação de disponibilidade de marca.

## Paleta fria

| Token | Hex | Uso | Contraste verificado |
| --- | --- | --- | --- |
| navy | `#14243A` | Painel da marca e títulos | 14,52:1 sobre gelo |
| primary | `#375E85` | Botão principal, foco e ações | 6,77:1 com branco |
| slate | `#53677D` | Texto secundário | 5,83:1 sobre branco |
| ice | `#F3F7FB` | Fundo da tela e campos | Superfície clara |
| paleBlue | `#DCEAF5` | Logotipo e detalhes no painel escuro | 12,75:1 sobre marinho |
| line | `#DCE5EE` | Divisórias decorativas e bordas | Não usar como texto |

Contrastes calculados por luminância relativa sRGB para cores sólidas. O logotipo rasterizado possui suavização e não é coberto pelo cálculo dos tokens. Campos também têm rótulos persistentes e preenchimento; o foco usa borda azul de 2 px. Os campos ficam agrupados em um cartão branco, com o acesso demonstrativo em uma área separada.

## Tipografia e layout

Uma família sans-serif do sistema, sem dependência de fonte externa. Pesos 400/600/700 e entrelinha de 1,2 nos títulos e 1,6–1,7 nos textos.

| Uso | Tamanho |
| --- | --- |
| Rótulos da marca | 10–11 px |
| Avisos e dados de teste | 12 px |
| Apoio do formulário | 14 px |
| Botão e apoio da marca | 15 px |
| Título do formulário | 29 px |
| Título do painel | 36 px |

A partir de 960 px, o painel da marca e o formulário aparecem lado a lado. Abaixo disso, há um cabeçalho compacto com logo e formulário em coluna. Ambas as áreas podem rolar em telas de pouca altura. O logo tem descrição semântica e os controles preservam nomes acessíveis.

## Escopo do tema

O login aplica os tokens via `loginTheme`, isolado do tema legado da agenda. O painel escuro usa marinho como superfície, branco nos títulos e azul claro no apoio; o formulário usa branco/gelo. Isso não implementa um seletor global de modo escuro. Próxima etapa visual: estender os tokens à agenda, equipe, serviços e diálogos após validar esta direção com o usuário.
