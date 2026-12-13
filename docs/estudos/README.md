# Estudos: Zen no Windows e no Mac

Antes de portar, estudamos como cada sistema funciona por dentro, pra não errar no que importa: onde o ícone mora, como bloquear sem pedir senha toda vez, o que fura o bloqueio e o que cada sistema exige pra confiar no app.

| Arquivo | O que tem |
|---|---|
| [windows.md](windows.md) | Bandeja do Windows 11, hosts, serviço + named pipe, políticas dos navegadores, APIs de atividade, assinatura e SmartScreen |
| [macos-visual.md](macos-visual.md) | Como o Zen deve parecer na barra do Mac (ícone, painel, cliques, notch) e o checklist pra quem tem um Mac testar |
| [macos.md](macos.md) | Barra de menus, hosts e Private Relay, `SMAppService`, Developer ID, políticas dos navegadores, permissões de Acessibilidade |
| [redteam.md](redteam.md) | Um revisor independente tentou derrubar os dois estudos. Achou 13 problemas, 2 críticos. O que ele achou e o que mudou |

Método: cada afirmação tem link pra fonte (de preferência documentação oficial da Microsoft, da Apple, do Chromium e da Mozilla). O que não foi confirmado está marcado **não verificado** e vira teste obrigatório no protótipo.

## O que é igual nos três sistemas

A lógica que já existe em [`zen@flint.app.br/nucleo/`](../../zen@flint.app.br/nucleo/) é JavaScript puro, sem GNOME, e já tem testes. Ela continua sendo o coração:

- cortar o tempo em trechos e decidir o que é "foco real" (`trechos.js`);
- somar dia, semana e mês (`stats.js`);
- validar e expandir domínios (`hosts.js`);
- o desenho do Zen (`zen-svg.js`).

Também se repetem, em todo sistema:

- **bloqueio pelo hosts**, entre `# >>> zen` e `# <<< zen`;
- **um ajudante com privilégio** que só sabe `on` / `off` / `status`;
- **o DNS seguro do navegador desligado por política**.

## O que muda

| | Linux (GNOME) | Windows | macOS |
|---|---|---|---|
| Onde mora | Barra de cima | Área de notificação (nasce escondida no "^") | Barra de menus (pode sumir atrás do notch) |
| Ajudante com privilégio | `pkexec` + polkit | **Feito:** serviço do Windows (LocalSystem) + named pipe só do dono | **Feito:** o mesmo script do Linux em `/Library/PrivilegedHelperTools` + regra do `sudo` (o estudo previa daemon via `SMAppService` + XPC) |
| Precisa de assinatura? | Não | **Não**, porque o app é compilado no próprio PC com o `csc.exe` do .NET Framework 4.8. Só o Smart App Control em modo de bloqueio barra (o instalador confere e avisa) | **Não**, porque o app é compilado no próprio Mac pelo `./instalar.sh` (o estudo previa Developer ID pago) |
| Política do navegador | Arquivo JSON | Só se o teste mostrar que precisa | Só se o teste mostrar que precisa |
| Saber o título da aba | Não precisa mais: com o Modo Code ligado, tudo conta | Não precisa | Não precisa (e por isso o Mac não pede permissão nenhuma) |
| "Ficou parado" | Por evento | Consulta periódica | Consulta periódica |
| Maior furo conhecido | `sudo` no terminal | Defender restaurar o hosts / VPN com DNS próprio | Safari com Private Relay (a testar) |

## O que foi feito no Windows (13/12/2026, beta)

- **App de bandeja em C# 5 (WinForms)**, compilado no próprio PC pelo `instalar.cmd` com o `csc.exe` que já vem no Windows. Sem SDK, sem baixar binário. Código em [`win/Fontes/`](../../win/Fontes/).
- **O núcleo foi portado pra C#** (não há motor JS garantido em todo Windows). Pra não divergir, `scripts/vetores.mjs` gera `testes/vetores.json` com a conta do JS, e o `ZenAutoteste.exe` confere no CI que o C# dá exatamente o mesmo (stats, trechos, hosts, config).
- **Serviço do Windows** é o único que escreve no hosts. O app fala com ele por named pipe que só o usuário que instalou (e o SYSTEM) abre. A espera de 60 s e o "ligado só acrescenta" moram no ajudante, dentro do serviço. Se o Defender ou alguém limpar o hosts com o modo ligado, o serviço regrava (no máximo 3 vezes em 10 min).
- **Sinais:** janela em foco por `SetWinEventHook`, parado por `GetLastInputInfo` a cada 15 s (só com o modo ligado), tela travada e suspensão pelos eventos do sistema, e retrato gravado no `WM_QUERYENDSESSION`.
- **Painel desenhado à mão (GDI+)**, igual ao do Linux e do Mac. O CI desenha cada tela em PNG (artefato `retratos-windows-*`).
- **Como é testado sem Windows:** em Windows Server 2022 e 2025, a cada mudança: compila sem nenhum aviso, confere o núcleo, passa o ajudante nos mesmos testes do python, bloqueia de verdade (`instagram.com` → `0.0.0.0`), **instala pelo `instalar.cmd`**, abre o app, fala com o serviço pelo cano, simula o antivírus limpando o hosts, confere a permissão do cano e **desinstala** conferindo que não sobrou nada.
- **O que o CI não reproduz:** o Smart App Control (não existe no Windows Server) e o ícone na bandeja de um Windows 11 de verdade. Por isso é beta.

## O que foi feito no Mac (09/12/2026)

O Mac saiu antes do Windows, por um caminho mais simples do que o estudo previa:

- **App nativo em Swift** (AppKit pro ícone e o painel, SwiftUI pras telas), **compilado no próprio Mac** pelo `./instalar.sh`, só com as Command Line Tools. Código-fonte em [`mac/`](../../mac/).
- **O núcleo em JavaScript é o mesmo do Linux**, rodando no JavaScriptCore que já vem no macOS. Nada reescrito, e os mesmos testes valem pros dois.
- **O ajudante root é o mesmo script python.** Fica em `/Library/PrivilegedHelperTools` (pasta só do root; `/usr/local` não serve porque o Homebrew no Intel deixa gravável pelo usuário). É liberado por uma regra do `sudo` validada com `visudo` antes de entrar no lugar. A espera de 60 s mora no ajudante, como o red team pediu.
- **Por que não Tauri + `SMAppService`:** daemon com `SMAppService` exige Developer ID pago, e app compilado no Mac tem assinatura ad-hoc, que o macOS esquece a cada recompilação. Compilar no Mac + `sudoers` resolve os dois, sem custo e sem aviso de "desenvolvedor não identificado".
- **Como é testado sem Mac:** a cada mudança, o CI compila e assina em macOS 15 e 26. Também roda um autoteste e tira prints reais da tela com o painel aberto. Além disso, **instala de verdade**, confere que `instagram.com` passa a resolver pra `0.0.0.0`, testa a espera de 55 s e desinstala conferindo que não sobrou nada.
- **O que ainda só gente com Mac confere** está no [checklist](macos-visual.md#checklist-pra-quem-tem-um-mac), que virou o modelo de issue "Teste no Mac".

## A arquitetura recomendada (estudo original, antes do Mac sair)

**Tauri 2 nos dois sistemas**, com uma janelinha web só (HTML/CSS no visual do Zen). Corrigido pelo red team (RT-03): o contador de foco **não pode** morar na webview, porque ela morre ao fechar e ele precisa ouvir cada evento em tempo real.

```
┌──────────────── app residente (usuário comum, Rust) ─────────────┐
│  ícone na bandeja/barra  ·  eventos do sistema                   │
│  contador de foco + stats (trechos.js e stats.js portados,       │
│  mesmos testes como vetores compartilhados)                      │
│  ┌─ janelinha web (nasce no clique, morre ao fechar) ──────────┐ │
│  │  só desenha: Zen, Modo Code, Stats, Bloqueios               │ │
│  └─────────────────────────────────────────────────────────────┘ │
└───────────────┬──────────────────────────────────────────────────┘
                │ on / pedir-off / off / status   (pipe no Windows, XPC no Mac)
┌───────────────┴──────────────────────────────────────────────────┐
│  ajudante com privilégio (serviço no Win, daemon no Mac)         │
│  · grava o bloco no hosts + limpa o cache DNS                    │
│  · a espera de 60 s mora AQUI, não na interface                  │
│  · com o modo ligado, só aceita adicionar site                   │
│  · lista validada, teto de 1000, domínios proibidos              │
│  · vigia o hosts e regrava se alguém apagar o bloco              │
│  · estado com dono: só quem ligou desliga                        │
└──────────────────────────────────────────────────────────────────┘
```

**Por que Tauri e não Swift no Mac:**

- uma interface só pros dois sistemas;
- o Windows não tem alternativa melhor;
- o único buraco do Tauri no Mac (`SMAppService`) é uma chamada de API, que dá pra fazer com `objc2`.

Se o protótipo do Mac provar que essa ponte é frágil, a barra do Mac vira Swift e a janelinha continua a mesma.

**Regra de leveza (a mesma do GNOME):**

- a janelinha web só existe enquanto o menu está aberto;
- a única consulta periódica ("ficou parado?") só roda com o Modo Code ligado;
- a latência de criar a webview no clique ainda precisa ser medida (RT-12). Plano B: menu nativo pra ligar e desligar, e webview só nas Stats.

## Ordem sugerida

1. **Protótipo de 1 dia em cada sistema, só pra derrubar os riscos "não verificados":**
   - o hosts bloqueia com o DNS seguro em `secure` no Chrome, Edge e Brave, e com o DNS criptografado do Windows ligado?
   - o Firefox com TRR ligado pega o bloqueio depois de reiniciar?
   - o Safari respeita o hosts, com e sem Private Relay?
   - o daemon assinado sobe no Sequoia/Tahoe?
   - quanto demora pra abrir a webview no clique?
2. **Windows primeiro:** não exige gastar com assinatura pra funcionar, e é o maior público no Brasil.
3. ~~Mac quando houver Developer ID (US$ 99/ano).~~ Saiu antes, sem Developer ID (veja acima).
