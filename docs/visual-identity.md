# Identidade visual — login BARBER

Marca provisória **BARBER**, com uma silhueta horizontal de tesoura e o nome vazado dentro da lâmina, implementada em `lib/ui/barber_logo.dart`. O emblema ilustrado anterior permanece apenas como arquivo histórico, fora dos assets empacotados. Nome sujeito à definição da barbearia; não representa verificação de disponibilidade de marca.

O logo abre e fecha a tesoura duas vezes na entrada, ao passar o mouse, tocar ou ativar por Enter/Espaço. Cada execução dura 1,4 segundo e termina em repouso, sem timer nem loop contínuo. `MediaQuery.disableAnimations` interrompe e desativa o movimento; `FocusableActionDetector` oferece foco visível e teclado. O `CustomPainter` repinta apenas a marca, isolada por `RepaintBoundary`, sem reconstruir o formulário a cada frame.

## Paleta fria

| Token | Hex | Uso | Contraste verificado |
| --- | --- | --- | --- |
| navy | `#14243A` | Silhueta da tesoura e títulos | 14,52:1 sobre gelo |
| primary | `#375E85` | Botão principal, foco e ações | 6,77:1 com branco |
| slate | `#53677D` | Texto secundário | 5,83:1 sobre branco |
| ice | `#F3F7FB` | Fundo da tela e campos | Superfície clara |
| paleBlue | `#DCEAF5` | Detalhes de identidade reservados | 12,75:1 sobre marinho |
| line | `#DCE5EE` | Divisórias decorativas e bordas | Não usar como texto |

Contrastes calculados por luminância relativa sRGB para cores sólidas. A marca vetorial usa uma silhueta marinho sobre branco, com tipografia recortada em transparência através de uma camada isolada de composição. Campos também têm rótulos persistentes e preenchimento; o foco usa borda azul de 2 px. Os campos ficam agrupados em um cartão branco, com o acesso demonstrativo em uma área separada.

## Tipografia e layout

Uma família sans-serif Roboto empacotada localmente, sem dependência de download de fonte. Pesos 400/500/700; 600 usa o peso mais próximo disponível. Licença em `assets/fonts/LICENSE.txt`. Entrelinha de 1,2 nos títulos e 1,6–1,7 nos textos.

| Uso | Tamanho |
| --- | --- |
| Rótulos da marca | 10–11 px |
| Avisos e dados de teste | 12 px |
| Apoio do formulário | 14 px |
| Botão e apoio da marca | 15 px |
| Título do formulário | 29 px |
| Marca recortada na lâmina | 32 unidades no desenho vetorial |

O login usa uma única coluna de até 460 px em desktop e celular. O logo fica dentro do cartão do formulário, alinhado à borda esquerda dos campos, respeitando a proporção da tesoura. O painel lateral foi removido. A página pode rolar em telas de pouca altura. O logo tem descrição semântica e os controles preservam nomes acessíveis.

## Escopo do tema

O login aplica os tokens via `loginTheme`, isolado do tema legado da agenda. O cartão usa branco, com silhueta marinho e fundo gelo. A tipografia vazada revela o fundo do cartão. Isso não implementa um seletor global de modo escuro. Próxima etapa visual: estender os tokens à agenda, equipe, serviços e diálogos após validar esta direção com o usuário.
