# Zen no Mac: como ele deve parecer

> Estudo feito em 09/12/2026, antes de escrever o código da barra de menus.
> As regras saem das Human Interface Guidelines da Apple, da documentação do AppKit e do código de apps de barra open source que funcionam bem: [Stats](https://github.com/exelban/stats) e [Itsycal](https://github.com/sfsam/Itsycal).
> O que nenhuma fonte confirmou está marcado **não verificado**.
>
> **Testou num Mac e algo não bate com isto?** Abra uma issue com o modelo "Teste no Mac". O [checklist](#checklist-pra-quem-tem-um-mac) no fim desta página é o roteiro.

## O ícone na barra

| Decisão | Valor | Por quê |
|---|---|---|
| Altura útil | **22 pt**, sem fixar no código | A barra mede 24 pt ([HIG](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)), 37 pt em Mac com notch, e ~30 pt no Tahoe segundo um dev ([fórum](https://developer.apple.com/forums/thread/811718), não verificado). A área do item continua 22 pt ([Bjango](https://bjango.com/articles/designingmenubarextras/), [`thickness`](https://developer.apple.com/documentation/appkit/nsstatusbar/thickness)). O ícone é centralizado na vertical |
| Tamanho da flor | Tela de 18×18 pt, flor de ~16 pt, em @1x e @2x | Um glifo redondo de 16 pt tem o mesmo peso visual dos ícones do sistema ([Bjango](https://bjango.com/articles/designingmenubarextras/)) |
| Cor | **Template**: só preto + transparência (`isTemplate = true`) | O sistema pinta de claro ou escuro, e realça quando o painel abre ([HIG](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)). No Tahoe a barra é transparente sobre o papel de parede ([MacRumors](https://www.macrumors.com/2025/06/23/macos-tahoe-beta-2-menu-bar-background/)): ícone colorido perderia contraste. **O coral do Zen mora dentro do painel**, não na barra |
| Desligado / ligado | Flor **vazada** quando desligado, flor **cheia** quando o Modo Code está ligado | Troca de variante do template, padrão do macOS. O texto ao lado reforça |
| Texto ao lado | `47m` (curto), dígitos de largura fixa, 13 pt | `monospacedDigitSystemFont` evita que a largura "pule" a cada minuto. 13 pt é o texto padrão do macOS ([HIG](https://developer.apple.com/design/human-interface-guidelines/typography)). Curto por causa do notch. Que bata exatamente com o relógio do sistema é **não verificado** |
| Largura | `variableLength` com texto, `squareLength` sem | [`squareLength`](https://developer.apple.com/documentation/appkit/nsstatusitem/squarelength) é a largura de um ícone do sistema |
| Posição salva | `autosaveName = "zen"` | Quem arrasta o ícone com ⌘ não perde a posição ao reiniciar |

## Os cliques

- **Clique esquerdo** abre e fecha o painel. O ícone fica **realçado** enquanto ele está aberto (`button.highlight`).
- **Clique direito ou ctrl-clique** abre um menu curto: Abrir, Iniciar com o Mac, Ver no GitHub, Sair (⌘Q).
- **Também tem "Sair" dentro do painel.** O app não aparece no Dock (`LSUIElement`), e no Tahoe o clique direito na borda de cima às vezes não chega ao item ([fórum](https://developer.apple.com/forums/thread/811718)).
- **Fecha com Esc, com clique fora ou com clique no ícone de novo.**

## O painel

| Decisão | Valor | Por quê |
|---|---|---|
| Tipo | **Painel sem setinha** (`NSPanel`), não popover | É o estilo da Central de Controle, e o mesmo do Stats. Dá controle de raio, material e tamanho. A HIG aceita painel quando a função é rica demais pra um menu ([HIG](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)) |
| Largura | 360 pt | Mesma janelinha do GNOME. O Stats usa 280 pt e a Central de Controle ~300 a 320 pt (**não verificado**) |
| Posição | Centralizado no ícone, **4 pt** abaixo da barra, **no mínimo 10 pt** da borda da tela | O Stats usa 3 pt de folga ([popup.swift](https://github.com/exelban/stats/blob/master/Kit/module/popup.swift)) e o Itsycal 10 pt de margem da borda ([ItsycalWindow.m](https://github.com/sfsam/Itsycal/blob/master/Itsycal/ItsycalWindow.m)). A conta usa a tela do próprio ícone, então funciona no segundo monitor |
| Espaços e tela cheia | Aparece por cima de app em tela cheia e em qualquer Space | `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`, nível `.popUpMenu` |
| Material | macOS 13 a 15: `NSVisualEffectView` `.popover`. macOS 26+: vidro (`glassEffect`) só na moldura | O vidro do Tahoe vai nos controles, não no conteúdo ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). Cards e gráfico ficam opacos |
| Cantos | 16 pt até o 15. **26 pt no 26+** | O Tahoe passou as janelas pra 26 pt ([Macworld](https://www.macworld.com/article/3296283/macos-tahoes-enormous-window-corner-radii-make-so-much-sense-now.html)). O raio dos menus é **não verificado** |
| Sombra | A do sistema (`hasShadow`) | Nada de sombra desenhada à mão |
| Animação | Nenhuma ou um fade curto | Igual ao Stats |
| Claro / escuro | **Segue o sistema** | A HIG pede respeitar o modo do sistema, sem seletor de tema no app ([HIG Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)). O escuro usa a paleta do GNOME (`#0d0d0e`, `#141416`, `#1b1b1d`). O claro usa cores do sistema. O coral é o destaque nos dois |
| Fontes | SF Pro na interface. **SF Pro Rounded** no nome do Zen e nos números grandes | Combina com a fofura do Zen sem empacotar fonte de terceiro. Tamanhos da HIG: corpo 13, legenda 10 a 11, título 15 a 22 ([HIG](https://developer.apple.com/design/human-interface-guidelines/typography)) |
| Acessibilidade | Reduzir Transparência → painel opaco. Aumentar Contraste → bordas visíveis | [`accessibilityDisplayShouldReduceTransparency`](https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldreducetransparency), atualizado quando a opção muda |
| Teclado | Campo de adicionar site aceita digitar sem clicar antes | Painel sem barra de título não recebe teclado sozinho: `canBecomeKey = true` ([doc](https://developer.apple.com/documentation/appkit/nswindow/canbecomekey)) |

## O notch e a barra lotada

- **Quando falta espaço, o macOS esconde ícones atrás do notch sem avisar o app** (`isVisible` continua `true`, [doc](https://developer.apple.com/documentation/appkit/nsstatusitem/isvisible)). Não tem como detectar.
- **O que fazemos:**
  - texto curto (`47m`);
  - opção de esconder o texto;
  - atalho de teclado pra abrir o painel mesmo com o ícone escondido.
- **No Tahoe,** o usuário pode desligar o ícone em Ajustes → Barra de Menus ([9to5Mac](https://9to5mac.com/2025/06/28/new-macos-tahoe-feature-solves-common-complaint/)).
- **No macOS 27,** chegou uma gestão leve dos ícones que transbordam ([mjtsai](https://mjtsai.com/blog/2026/09/25/golden-gate-and-the-notch/)). Testar nele também.

## Abrir junto com o Mac

- **Usamos LaunchAgent**, um arquivo em `~/Library/LaunchAgents`, ligado com `launchctl bootstrap gui/$UID`.
- **Por que não `SMAppService.mainApp`:** ele dá "Operation not permitted" em app sem assinatura estável ([fórum](https://developer.apple.com/forums/thread/799910)), e cada recompilação gera um aviso novo ([LaunchAtLogin #100](https://github.com/sindresorhus/LaunchAtLogin/issues/100)).
- **O aviso "Item de segundo plano adicionado" aparece uma vez.** É do sistema e não dá pra esconder ([Eclectic Light](https://eclecticlight.co/2023/02/15/controlling-login-and-background-items-in-ventura/)).

## Permissões

**Nenhuma.** Com o Modo Code ligado todo o tempo conta, em qualquer app. Só precisamos saber se você mexeu no mouse ou no teclado, e isso vem do `CGEventSource`, sem permissão. O app em foco (só pra dar nome nas Stats) vem do `NSWorkspace`, também sem permissão.

Isso também evita uma pegadinha: app compilado no próprio Mac tem assinatura ad-hoc, e a Apple diz que o macOS não reconhece esse app depois de uma recompilação ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)). Uma permissão de Acessibilidade seria pedida de novo a cada atualização.

## Checklist pra quem tem um Mac

Roda o `./instalar.sh`, liga o Modo Code e confere. Se algum item falhar, abre uma issue com o número dele, a versão do macOS e o modelo do Mac (com ou sem notch, Intel ou Apple Silicon).

1. A flor está nítida (sem borrão) e centralizada na vertical da barra.
2. Dá pra ler a flor com papel de parede claro e escuro, com "Mostrar fundo da barra de menus" ligado e desligado (Tahoe).
3. A flor troca de cor sozinha entre claro e escuro, e fica realçada com o painel aberto.
4. Desligado mostra a flor vazada; ligado mostra a flor cheia e `Nm`.
5. O texto `47m` não muda de largura a cada minuto.
6. O painel abre centralizado no ícone, logo abaixo da barra, sem encostar na borda da tela.
7. Com o ícone no segundo monitor, o painel abre no segundo monitor.
8. Esc fecha, clique fora fecha, clique no ícone de novo fecha.
9. Dá pra digitar um site na aba Bloqueios sem clicar antes no painel.
10. Clique direito abre o menu com Sair; e tem Sair dentro do painel.
11. O painel abre por cima de um app em tela cheia.
12. Com Reduzir Transparência, o painel fica opaco. Com Aumentar Contraste, as bordas aparecem.
13. O painel segue o claro/escuro do sistema, inclusive no modo Automático com ele aberto.
14. Arrastar o ícone com ⌘ e reiniciar o Mac mantém a posição.
15. Depois de reiniciar, o Zen volta sozinho. Não aparece no Dock nem no ⌘Tab.
16. Com o Modo Code ligado, `instagram.com` não abre no Safari, no Chrome e no Firefox (recarregue abas já abertas).
17. Desligar passa pelas duas perguntas e pelos 60 segundos.
