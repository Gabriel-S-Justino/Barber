# Identidade visual — login BARBER

O logo usa a referência enviada pelo usuário: tesoura clássica com anéis no topo, lâminas para baixo e navalha cruzada ao fundo. O arquivo `assets/branding/scissors-razor-emblem.png` é uma adaptação da imagem por edição assistida, com fundo transparente e silhuetas azul-marinho. Não contém nomes, palavras ou inscrições. As versões anteriores ficam fora dos assets empacotados.

A moldura é desenhada pelo Flutter em `lib/ui/barber_logo.dart`: linhas duplas, pequenos detalhes nos cantos e faixas laterais inspiradas no poste de barbearia em azul-marinho, azul e branco. O emblema fica centralizado e preserva sua proporção. Moldura e imagem são estáticas e alinhadas à coluna do formulário, com descrição semântica única. O conjunto não tem ação de clique ou animação.

## Paleta fria

| Token | Hex | Uso | Contraste verificado |
| --- | --- | --- | --- |
| navy | `#14243A` | Silhueta da tesoura e títulos | 14,52:1 sobre gelo |
| primary | `#375E85` | Botão principal, foco e ações | 6,77:1 com branco |
| slate | `#53677D` | Texto secundário | 5,83:1 sobre branco |
| ice | `#F3F7FB` | Fundo da tela e campos | Superfície clara |
| paleBlue | `#DCEAF5` | Detalhes de identidade reservados | 12,75:1 sobre marinho |
| line | `#DCE5EE` | Divisórias decorativas e bordas | Não usar como texto |

Contrastes calculados por luminância relativa sRGB para cores sólidas. O emblema usa silhuetas marinho sobre gelo; a moldura usa os mesmos tons frios. Campos também têm rótulos persistentes e preenchimento; o foco usa borda azul de 2 px. Os campos ficam agrupados em um cartão branco, com o acesso demonstrativo em uma área separada.

## Tipografia e layout

Roboto é a fonte da interface, empacotada localmente, sem dependência de download. Não há tipografia no emblema ou na moldura. Pesos 400/500/700; 600 usa o peso mais próximo disponível. Licença em `assets/fonts/LICENSE.txt`. Entrelinha de 1,2 nos títulos e 1,6–1,7 nos textos.

| Uso | Tamanho |
| --- | --- |
| Rótulos da marca | 10–11 px |
| Avisos e dados de teste | 12 px |
| Apoio do formulário | 14 px |
| Botão e apoio da marca | 15 px |
| Título do formulário | 29 px |

O login usa uma única coluna de até 460 px em desktop e celular. O logo fica dentro do cartão do formulário, alinhado à borda esquerda dos campos, respeitando a proporção da tesoura. O painel lateral foi removido. A página pode rolar em telas de pouca altura. O logo tem descrição semântica e os controles preservam nomes acessíveis.

## Escopo do tema

O login aplica os tokens via `loginTheme`, isolado do tema legado da agenda. O cartão usa branco, com emblema marinho e moldura sobre gelo. Isso não implementa um seletor global de modo escuro. Próxima etapa visual: estender os tokens à agenda, equipe, serviços e diálogos após validar esta direção com o usuário.
