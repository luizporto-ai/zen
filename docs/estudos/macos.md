# Zen no macOS: estudo

> Estudo feito em 09/12/2026, antes de escrever uma linha de código pro Mac.
> Toda afirmação tem fonte. O que nenhuma fonte oficial confirmou está marcado **não verificado**, e vira teste obrigatório no protótipo.
> O red team que tentou derrubar este estudo está em [redteam.md](redteam.md).

## O objetivo

Fazer no macOS 13+ (Ventura até o 26 Tahoe) o mesmo que a extensão faz no GNOME:

| No GNOME | No macOS |
|---|---|
| Florzinha na barra de cima | Ícone na barra de menus (lado direito, perto do relógio) |
| Menu que abre ao clicar | Janelinha tipo popover saindo do ícone |
| `/etc/hosts` + ajudante via `pkexec` | `/etc/hosts` (é `/private/etc/hosts`) + daemon registrado com `SMAppService` |
| Política que desliga o DNS seguro do navegador | Firefox: plist de política. Chrome: só vale de verdade com perfil de configuração |
| Sinais do GNOME | `NSWorkspace` (app em foco, suspensão, desligar), `CGEventSource` (parado), Acessibilidade (título da janela) |

## 1. O ícone na barra de menus

- **`MenuBarExtra`** (SwiftUI, macOS 13+) com estilo `.window` abre uma janelinha tipo popover. Se o usuário remove o item, um app que só vive na barra é encerrado. `LSUIElement=true` tira o app do Dock.
  Fonte: [MenuBarExtra (Apple)](https://developer.apple.com/documentation/swiftui/menubarextra)
- **`NSStatusItem` + `NSPopover`** dá mais controle (fechar ao clicar fora, tamanho, posição). Que o `MenuBarExtra` seja limitado pra uma janelinha rica é **não verificado**: decidir no protótipo.
- **O notch dos MacBooks esconde ícones** quando a barra enche, e o app **não tem como saber** (`isVisible` continua `true`). Fontes: [Jesse Squires](https://www.jessesquires.com/blog/2023/12/16/macbook-notch-and-menu-bar-fixes/), [Apple Discussions](https://discussions.apple.com/thread/255503848).
- **No macOS 26 Tahoe** o usuário liga e desliga ícones em Ajustes do Sistema → Barra de Menus ([Apple](https://support.apple.com/guide/mac-help/mchl4af84660/26/mac)).
- **Ícone como "template image"** (só a forma, em alfa): o sistema pinta de claro ou escuro sozinho. No Tauri é `icon_templated` ([docs.rs](https://docs.rs/tauri/latest/tauri/tray/struct.TrayIconBuilder.html)). **Consequência:** a florzinha coral vira silhueta monocromática na barra, e a cor fica dentro da janelinha. É o padrão do Mac.

## 2. O bloqueio pelo hosts

- `/etc` é atalho pra `/private/etc`. Escrever no hosts exige root (consenso, sem página oficial: **não verificado** oficialmente).
- **Limpar o cache depois de gravar:** `killall -HUP mDNSResponder` (10.10.4+) e `dscacheutil -flushcache` ([Apple, arquivado](https://support.apple.com/en-ca/101481)). **Decisão:** o daemon roda os dois a cada liga/desliga.
- **Chrome com DNS seguro desligado** resolve pelo sistema (`getaddrinfo`, que lê o hosts) ou pelo resolvedor interno, que também lê o hosts ([README de DNS do Chromium](https://chromium.googlesource.com/chromium/src/+/main/net/dns/README.md)).
- **Firefox com DNS seguro (TRR) ligado** lê o hosts uma vez só, quando o TRR liga. Domínio novo só pega depois de reiniciar o Firefox (red team, RT-01). O app detecta pelo `prefs.js` e avisa.
- **Safari com Retransmissão Privada do iCloud (Private Relay):** a Apple diz que os registros DNS vão criptografados ([Apple](https://support.apple.com/en-us/102602)) e não fala do hosts. **Não verificado: é o maior ponto cego do Mac.** Testar no primeiro protótipo. Se furar, o app detecta e pede pra desligar "Limitar rastreamento de endereço IP" ([Apple](https://support.apple.com/en-us/102022)) ou a Retransmissão. O Private Relay exige iCloud+ (pago), e há relato de Safari ignorando o hosts mesmo sem ele (RT-07): o teste cobre Safari com e sem Relay, e em janela privada.

## 3. As alternativas que a Apple prefere (e por que não agora)

| Caminho | Serve? | Por quê |
|---|---|---|
| **Tempo de Uso / FamilyControls** | **Não** | A autorização `.individual` (uso próprio) só existe no iOS/iPadOS 16+ ([Apple](https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization(for:))). E distribuir exige aprovação do entitlement `family-controls` ([Apple](https://developer.apple.com/documentation/familycontrols)) |
| **Filtro de conteúdo / proxy de DNS (NetworkExtension)** | Depois | É o caminho "certo": funciona como extensão de sistema com Developer ID, sem MDM ([TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment)), e não é furado pelo Private Relay ([Apple](https://developer.apple.com/documentation/networkextension/content-filter-providers)). Custa semanas, entitlement e aprovação do usuário |
| **URL Filter (novo no macOS 26)** | Não | Só cobre WebKit e URLSession, e exige servidor com PIR e filtro de Bloom ([Apple](https://developer.apple.com/documentation/networkextension/url-filters)) |
| **hosts** | **Sim, pra v1** | Simples, igual ao Linux, cobre todos os navegadores com o DNS seguro desligado. O furo possível é o Safari com Private Relay |

## 4. Ligar e desligar sem pedir senha toda vez

- **`SMAppService.daemon(plistName:)`** (macOS 13+): o plist do daemon vai dentro do app (`Contents/Library/LaunchDaemons`). O daemon roda como root e **só sobe depois que o usuário aprova** em Ajustes → Geral → Itens de Início. `openSystemSettingsLoginItems()` abre essa tela.
  Fontes: [SMAppService (Apple)](https://developer.apple.com/documentation/servicemanagement/smappservice), [fórum da Apple](https://developer.apple.com/forums/thread/766351)
- O antigo `SMJobBless` foi descontinuado no 13 ([Apple](https://developer.apple.com/documentation/servicemanagement/smjobbless(_:_:_:_:))).
- **Validar quem chama:** conversar por XPC e usar `NSXPCConnection.setCodeSigningRequirement(_:)`, que derruba a conexão se o outro lado não for o nosso app assinado ([Apple](https://developer.apple.com/documentation/foundation/nsxpcconnection/setcodesigningrequirement(_:))). Mesmo protocolo do Windows: `on`, `pedir-off` (a espera de 60 s mora no daemon, RT-04), `off`, `status`. Lista validada, com teto e lista de domínios proibidos (RT-10).
- **O ponto que decide tudo: precisa de Developer ID.** Quinn, da DTS da Apple: distribuição direta "requires Developer ID signing" ([fórum](https://developer.apple.com/forums/thread/751439)). Com assinatura ad-hoc, app e daemon dão problema ([fórum](https://developer.apple.com/forums/thread/799910)). No Sequoia há relato de daemon como "item de desenvolvedor não identificado" que não roda ([fórum](https://developer.apple.com/forums/thread/757463)).
  **Conclusão:** sem o Apple Developer Program (US$ 99/ano, valor **não verificado**) + notarização, não existe "liga sem senha" no Mac.
- **Gatekeeper:** no Sequoia acabou o Control-clique pra abrir app não assinado. Agora é Ajustes → Privacidade e Segurança ([Apple](https://developer.apple.com/news/?id=saqachfa)).

## 5. O DNS seguro dos navegadores

> **Corrigido pelo red team (RT-01).** O Chrome consulta o hosts antes de qualquer DNS seguro ([host_resolver_manager.cc](https://chromium.googlesource.com/chromium/src/+/main/net/dns/host_resolver_manager.cc)). Então, em tese, não precisa de política.

- **Decisão:** sem política por padrão. Testar Chrome, Edge e Brave com DNS seguro em `secure`.
- **Se precisar no Chrome:** `defaults write` só grava como **recomendada**, e o usuário reativa ([Chromium](https://www.chromium.org/administrators/mac-quick-start/)). **Obrigatória** só via perfil de configuração ([Google](https://support.google.com/chrome/a/answer/9037717)), aprovado à mão nos Ajustes. Gravar direto em `/Library/Managed Preferences` pelo daemon não é documentado (RT-08).
- **Firefox:** no lugar de política, detectar o TRR e pedir reinício. Se precisar de política: plist `org.mozilla.firefox` com `EnterprisePoliciesEnabled=true` + `DNSOverHTTPS` ([Mozilla](https://mozilla.github.io/policy-templates/)). Nunca o `policies.json` dentro do `Firefox.app`, que provavelmente quebra a assinatura.

## 6. Contar o foco real

| O que precisa | API | Por evento? |
|---|---|---|
| App em foco mudou | `NSWorkspace.didActivateApplicationNotification` ([Apple](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification)) | Sim |
| Qual app é (no lugar da "classe" do GNOME) | Bundle ID: `com.microsoft.VSCode`, `com.jetbrains.intellij`, `com.apple.Terminal` | n/a |
| Título da janela (só pro navegador) | Acessibilidade (`AXUIElement`, `kAXTitleAttribute`) ou Gravação de Tela (`kCGWindowName`). **Os dois pedem permissão** ([fórum](https://developer.apple.com/forums/thread/126860)) | Sim (com observador AX) |
| Ficou parado 3 min | `CGEventSource.secondsSinceLastEventType` ([Apple](https://developer.apple.com/documentation/coregraphics/cgeventsource/secondssincelasteventtype(_:eventtype:))) | **Não.** Consultar só com o modo ligado |
| Desligar / sair | `NSWorkspace.willPowerOffNotification` ([Apple](https://developer.apple.com/documentation/appkit/nsworkspace/willpoweroffnotification)) | Sim |
| Suspensão | `NSWorkspace.willSleepNotification` / `didWakeNotification` (nomes **não verificados**) | Sim |
| Tela bloqueada | `com.apple.screenIsLocked` / `Unlocked`: **não documentado**, a Apple não suporta ([fórum](https://developer.apple.com/forums/thread/686011)), mas o Chromium usa | Sim |

**Decisão (atualizada em 09/12/2026):** com o Modo Code ligado, todo o tempo conta, em qualquer app. Então o título da aba deixou de importar e **o Mac não pede Acessibilidade nenhuma**. Isso também elimina a pegadinha do app recompilado perder a permissão.

## 7. Tauri ou Swift?

- **O contador mora no processo residente, não na webview (RT-03).** Mesma decisão do Windows.

- **Tauri 2 dá conta da barra:** `TrayIconBuilder`, `ActivationPolicy::Accessory` (sem Dock), plugin positioner ([Tauri](https://v2.tauri.app/learn/system-tray/)). E reaproveita a mesma interface do Windows.
- **O que falta no Tauri:** não há binding pro `SMAppService`. Precisaria de `objc2` ou Swift via FFI. O plist dá pra empacotar com `bundle.macOS.files` ([config](https://v2.tauri.app/reference/config/)). Fluxo completo **não verificado**.
- **A pesquisa sugeriu** casca nativa em Swift rodando o `nucleo/` em JavaScriptCore. A decisão final está no [README dos estudos](README.md).

## Ciclo de vida e ambientes

Acrescentado depois do red team (RT-13):

- **Atualizar** exige registrar o daemon de novo.
- **Desinstalar** precisa tirar o bloco do hosts e desregistrar o daemon. Arrastar o app pro Lixo não faz isso: o app precisa de um botão "desinstalar".
- **Mac corporativo com MDM** pode já ter políticas e perfis: não mexer neles.
- **Modo Isolamento (Lockdown Mode):** não testado.
- **Apple Silicon e Intel:** build universal.

## Riscos que podem nos fazer errar

1. **Sem Developer ID + notarização, o daemon não roda.** Build open source sem assinatura não tem liga/desliga sem senha.
2. **Política do Chrome via `defaults` é só recomendada.** O usuário (ou a vontade) reativa o DNS seguro.
3. **Safari com Private Relay pode ignorar o hosts.** Testar primeiro.
4. **FamilyControls não existe pra uso individual no Mac.** Não planejar em cima dele.
5. **Título de janela exige permissão** de Acessibilidade ou Gravação de Tela.
6. **A notificação de tela bloqueada não é suportada** e pode quebrar numa atualização.
7. **O ícone pode sumir atrás do notch** ou ser desligado nos Ajustes do Tahoe.
8. **Atualizar o app exige registrar o daemon de novo.**
9. **O `policies.json` dentro do `Firefox.app`** pode quebrar a assinatura.
10. **"Parado" exige consulta periódica:** calibrar pra manter a CPU perto de zero.
