# Zen no Windows: estudo

> Estudo feito em 09/12/2026, antes de escrever uma linha de código pro Windows.
> Toda afirmação tem fonte. O que nenhuma fonte oficial confirmou está marcado **não verificado**, e vira teste obrigatório no protótipo.
> O red team que tentou derrubar este estudo está em [redteam.md](redteam.md).

## Decisão depois do Mac (09/12/2026)

O Mac saiu sem assinatura paga porque o app é compilado no próprio Mac. Pesquisamos se dá pra repetir isso no Windows:

- **Dá, com uma exceção.** O Windows já vem com o compilador C# do .NET Framework 4.8 (`%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`). O .NET Framework 4.8/4.8.1 vem em todo Windows 10 1903+ e Windows 11, e a Microsoft diz que não tem plano de remover ([versões](https://learn.microsoft.com/en-us/dotnet/framework/install/versions-and-dependencies)). Com ele dá pra fazer ícone na bandeja (WinForms), serviço do Windows e named pipe com permissão, tudo em C# 5.
- **A exceção é o Smart App Control em modo de bloqueio.** Ele barra código sem assinatura e sem reputação, inclusive o compilado na própria máquina, e não deixa liberar um app só ([Microsoft](https://support.microsoft.com/en-us/topic/what-is-smart-app-control-285ea03d-fa88-4d56-882e-6698afdb7003)). Ele só existe no Windows 11, começa em avaliação e se desliga sozinho na maioria das máquinas de dev. O estado fica em `HKLM\SYSTEM\CurrentControlSet\Control\CI\Policy\VerifiedAndReputablePolicyState` (0 desligado, 1 bloqueio, 2 avaliação).
- **Então:** `git clone` + `.\instalar.ps1` compila e instala, igual ao Linux e ao Mac. O instalador lê o estado do Smart App Control antes e, se estiver bloqueando, para e explica. Pra esse público, a saída futura é um instalador assinado (SignPath, grátis pra open source).
- **Mudou também:** com o Modo Code ligado tudo conta, então não precisa mais ler título de janela (sai o `EVENT_OBJECT_NAMECHANGE`). Parado 5 min desliga sozinho.

| Peça | Como fica |
|---|---|
| Ajudante do hosts | `win/Fontes/Ajudante.cs`, mesmo protocolo do ajudante python (`on`, `pedir-off`, `off`, `status`, `checar`). **Passa na mesma bateria de testes** do Linux/Mac, rodada contra o `.exe` no CI |
| Privilégio | Serviço do Windows (LocalSystem) que usa o mesmo ajudante, falando com o app por named pipe só do usuário que instalou |
| Bandeja e painel | WinForms: `NotifyIcon` + janela sem borda perto do ícone |
| Lógica de contagem | Portada pra C# 5, com os mesmos vetores de teste do `nucleo/` em JS (não há motor JS garantido em todo Windows) |
| Instalador | `instalar.ps1` que só chama executáveis (funciona mesmo com o PowerShell em modo restrito) |
| CI | windows-2022 e windows-2025: compila, roda os testes do ajudante contra o `.exe` e bloqueia de verdade no hosts (`Resolve-DnsName instagram.com` → `0.0.0.0`). O CI não reproduz o Smart App Control (não existe em Windows Server) |

O resto deste estudo (Tauri, assinatura) era o plano anterior e vale para o instalador assinado do futuro.

## O objetivo

Fazer no Windows 10/11 o mesmo que a extensão faz no GNOME:

| No GNOME | No Windows |
|---|---|
| Florzinha na barra de cima | Ícone na área de notificação (perto do relógio) |
| Menu que abre ao clicar | Janelinha (flyout) ancorada no ícone |
| `/etc/hosts` + ajudante via `pkexec` | `C:\Windows\System32\drivers\etc\hosts` + serviço do Windows |
| Política que desliga o DNS seguro do Firefox e do Chrome | Mesma ideia, via registro (`HKLM\SOFTWARE\Policies`) |
| Sinais do GNOME (janela em foco, parado, tela bloqueada, suspensão, desligar) | Win32: `SetWinEventHook`, `GetLastInputInfo`, `WTSRegisterSessionNotification`, `RegisterSuspendResumeNotification`, `WM_ENDSESSION` |

## 1. O ícone perto do relógio

- **Ícone novo nasce escondido** no menu "^" (overflow), e **só o usuário pode promovê-lo** pra barra. A doc oficial descreve isso desde o Windows 7 ([Notification area](https://learn.microsoft.com/en-us/windows/win32/shell/notification-area)). No Windows 11 a fonte é um moderador do [Microsoft Q&A](https://learn.microsoft.com/en-us/answers/questions/5600219/other-system-tray-icons-constantly-having-to-activ), que diz também que **app atualizado volta a ficar escondido** (corrigido pelo red team, RT-06).
- **Não existe API suportada pro app se fixar sozinho.** Fonte: [Raymond Chen, The Old New Thing](https://devblogs.microsoft.com/oldnewthing/20250929-00/?p=111637). Existe um valor de registro (`IsPromoted`) citado em fóruns, mas é gambiarra não suportada (**não verificado**). Não vamos usar.
- **Consequência de produto:** o primeiro uso, e o primeiro uso depois de cada atualização, precisam de uma tela que ensina a fixar. Manter o caminho do executável estável entre versões. Em Configurações → Personalização → Barra de tarefas → Outros ícones da bandeja do sistema, ou arrastando o ícone do "^" pra barra. Sem isso, o usuário "não acha o app".
- **Janelinha ancorada:** `Shell_NotifyIcon` com `NOTIFYICON_VERSION_4` e identidade por GUID, `Shell_NotifyIconGetRect` pra saber onde o ícone está e `CalculatePopupWindowPosition` pra posicionar.
  Fonte: [Shell_NotifyIconGetRect](https://learn.microsoft.com/en-us/windows/win32/api/shellapi/nf-shellapi-shell_notifyicongetrect)
- Ícone em 16 e 32 px via `LoadIconMetric`. Trocar entre claro e escuro lendo `SystemUsesLightTheme` no registro (**não verificado** em doc oficial).

## 2. O bloqueio pelo hosts

- **Arquivo:** `C:\Windows\System32\drivers\etc\hosts`, sem extensão (`hosts.txt` é ignorado). Escrever exige administrador.
- **Quando vale:** o serviço Cliente DNS carrega o hosts no cache quando inicia ([Microsoft, Windows Server](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2008-R2-and-2008/cc794948(v=ws.10))). A Wikipedia diz que ele relê quando o arquivo muda ([Hosts file](https://en.wikipedia.org/wiki/Hosts_file)); a Microsoft não confirma. **Decisão:** depois de gravar, sempre chamar `DnsFlushResolverCache` (o mesmo que `ipconfig /flushdns`).
- **O DNS criptografado do próprio Windows 11 não deve furar o hosts.** Ele mora dentro do Cliente DNS e só criptografa o caminho até o servidor ([DoH client support](https://learn.microsoft.com/en-us/windows-server/networking/dns/doh-client-support)). Inferência, **não verificado** explicitamente: testar.
- **Microsoft Defender:** a detecção `SettingsModifier:Win32/HostsFileHijack` dispara com domínios **da Microsoft** no hosts ([suporte Microsoft](https://support.microsoft.com/help/2764944/), [winhelponline](https://www.winhelponline.com/blog/windows-defender-hostsfilehijack-alert-telemetry-block/)). Instagram, TikTok e YouTube não são da Microsoft, mas **não dá pra garantir que nunca alerte**. Se o usuário clicar "Remover", o Defender restaura o hosts padrão e apaga o bloco. O serviço precisa detectar isso e regravar.
- **Pegadinhas a tratar** (**não verificadas**, viram teste): atributo somente-leitura posto por outro programa, codificação (gravar UTF-8 sem BOM ou ASCII), gravação atômica (temporário + renomear) e antivírus de terceiros travando o arquivo.

## 3. Ligar e desligar sem pedir senha toda vez

No Linux usamos `pkexec` + polkit. No Windows o equivalente seguro é:

- **Um serviço do Windows** (roda como LocalSystem), instalado uma vez pelo instalador, que só sabe duas coisas: gravar o bloco marcado e limpar o cache.
- **O app da bandeja** (sem privilégio) fala com ele por **named pipe**.
- **O pipe só aceita o usuário que está na frente do PC** (DACL para INTERACTIVE). Protocolo mínimo: `on`, `off`, `status`. A lista de sites fica num arquivo que só admin escreve, e o pipe não aceita texto livre que iria parar no hosts.
- **Não autenticar pelo PID do cliente.** `GetNamedPipeClientProcessId` dá o PID, mas o Project Zero mostrou que dá pra falsificar ([Project Zero](https://projectzero.google/2019/09/windows-exploitation-tricks-spoofing.html)). Conferir a assinatura do executável pelo PID é só uma camada extra.
- **Se usar `ImpersonateNamedPipeClient`, checar o retorno.** Se falhar, o código continua como SYSTEM ([doc](https://learn.microsoft.com/en-us/windows/win32/api/namedpipeapi/nf-namedpipeapi-impersonatenamedpipeclient)).
- **Criar o pipe com `FILE_FLAG_FIRST_PIPE_INSTANCE`**, pra outro processo não registrar o mesmo nome antes (**não verificado**).
- **O binário do serviço fica em `Program Files`**, que só admin escreve.
- **A espera de 60 s e a regra "com o modo ligado só dá pra adicionar" moram no serviço**, não na interface. Senão, quem fala direto com o pipe pula o atrito (RT-04). Protocolo: `pedir-off` → o serviço só aceita `off` 60 s depois.
- **A lista de sites vai pelo pipe**, validada, com teto de 1000, e com uma **lista de domínios proibidos** (Microsoft, Windows Update, Apple, Mozilla, Google APIs, antivírus). Isso evita que o ajudante vire ferramenta pra derrubar atualização ou antivírus (RT-10).
- **Estado com dono:** o hosts vale pra máquina toda. Se outro usuário estiver logado (troca rápida, RDP), só quem ligou desliga (RT-09). O cliente conecta com `SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION` e confere o servidor com `GetNamedPipeServerProcessId`.
- **O serviço vigia o hosts** (`ReadDirectoryChangesW`) e regrava o bloco com o modo ligado. Cobre o Defender restaurando o arquivo e o usuário editando como admin.

## 4. O DNS seguro dos navegadores

> **Corrigido pelo red team (RT-01, RT-02).** A versão anterior dizia que, com DNS seguro, o navegador ignora o hosts. Não é bem assim.

- **Chrome (e Edge/Brave, mesma base, não verificado):** o resolvedor consulta o hosts **antes** de qualquer DNS seguro, mesmo no modo `secure` ([host_resolver_manager.cc](https://chromium.googlesource.com/chromium/src/+/main/net/dns/host_resolver_manager.cc)). Em tese, não precisa de política nenhuma.
- **Firefox:** com o DNS seguro (TRR) ligado, ele lê o hosts **uma vez só**, quando o TRR liga (`network.trr.exclude-etc-hosts`, [StaticPrefList.yaml](https://github.com/mozilla-firefox/firefox/blob/main/modules/libpref/init/StaticPrefList.yaml)). Domínio que entra depois só vale quando o Firefox reinicia.
- **Por que evitar política no registro:** com qualquer política o Chrome mostra "gerenciado pela sua organização" ([Google](https://support.google.com/chrome/a/answer/9131254)). E os [critérios da Microsoft](https://learn.microsoft.com/en-us/defender-xdr/criteria) tratam como indesejado o software que "impede ou limita você de mudar configurações do navegador".

**Decisão:**

1. **Sem política por padrão.**
2. **Teste obrigatório no protótipo:** Chrome, Edge e Brave com DNS seguro em `secure` precisam respeitar o bloqueio.
3. **Firefox:** o app lê `network.trr.mode` no `prefs.js` do perfil. Se o TRR estiver ligado, avisa "reinicia o Firefox pra o bloqueio pegar".
4. **Se algum navegador furar mesmo assim**, a política entra como **opção explícita** do usuário e sai no desinstalar.

Referência das políticas, se precisar:

| Navegador | Onde | Valor |
|---|---|---|
| Edge | `HKLM\SOFTWARE\Policies\Microsoft\Edge` | `DnsOverHttpsMode` = `off` ([doc](https://learn.microsoft.com/en-us/deployedge/microsoft-edge-browser-policies/dnsoverhttpsmode)) |
| Chrome | `HKLM\SOFTWARE\Policies\Google\Chrome` | `DnsOverHttpsMode` = `off` |
| Brave | `HKLM\SOFTWARE\Policies\BraveSoftware\Brave` | `DnsOverHttpsMode` = `off` (há relato de ser ignorado, [fórum](https://community.brave.com/t/adding-a-policy-via-the-registry-is-not-taking-effect/491180)) |
| Firefox | `HKLM\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS` | `Enabled`=0, `Locked`=1 ([Mozilla](https://mozilla.github.io/policy-templates/#dnsoverhttps)) |

## 5. Contar o foco real

| O que precisa | API | Por evento? |
|---|---|---|
| Janela em foco mudou | `SetWinEventHook(EVENT_SYSTEM_FOREGROUND, WINEVENT_OUTOFCONTEXT)` ([doc](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwineventhook)) | Sim |
| Título da aba mudou | `EVENT_OBJECT_NAMECHANGE`, **filtrando** pro hwnd da janela em foco (sem filtro, inunda) | Sim |
| Qual app é (no lugar da "classe" do GNOME) | `GetWindowThreadProcessId` → `QueryFullProcessImageName` → `Code.exe`, `idea64.exe`, `WindowsTerminal.exe` | n/a |
| Ficou parado 3 min | `GetLastInputInfo` ([doc](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getlastinputinfo)) | **Não.** Só consultando. Usar um timer único para "último input + 3 min", e só com o modo ligado |
| Tela bloqueada | `WTSRegisterSessionNotification` → `WM_WTSSESSION_CHANGE` ([doc](https://learn.microsoft.com/en-us/windows/win32/api/wtsapi32/nf-wtsapi32-wtsregistersessionnotification)) | Sim |
| Suspensão | `RegisterSuspendResumeNotification` → `PBT_APMSUSPEND` ([doc](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registersuspendresumenotification)) | Sim |
| Desligar o PC | `WM_QUERYENDSESSION` (responder TRUE rápido, cerca de 5 s de limite) e `WM_ENDSESSION`: **gravar antes de retornar** ([doc](https://learn.microsoft.com/en-us/windows/win32/shutdown/wm-endsession)) | Sim |

O checkpoint de 1 em 1 minuto (`aberto.json`) que já existe no GNOME continua valendo como rede de segurança.

## 6. Assinatura e o aviso "o Windows protegeu o computador"

Fonte das linhas abaixo: [Code signing options (Microsoft Learn)](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options)

| Opção | Custo | Pessoa física no Brasil? | SmartScreen |
|---|---|---|---|
| Azure Artifact Signing (ex-Trusted Signing) | ~US$ 9,99/mês | **Não** (pessoa física só EUA e Canadá) | Reputação vem com o tempo |
| Certificado OV | US$ 150 a 300/ano | Sim | Reputação vem com o tempo |
| Certificado EV | US$ 400+/ano | Sim | Desde 2024 **não pula mais** o aviso |
| [SignPath Foundation](https://signpath.org/terms) | Grátis para open source | Sim, se o projeto qualificar | Igual ao OV |
| Microsoft Store | Grátis | Sim | Sem aviso (a Store assina) |

- **winget:** é um PR no `microsoft/winget-pkgs`. Exige instalador silencioso e URL direta, e passa por antivírus. Um app que mexe no hosts **pode ser marcado como PUA** ([requisitos](https://learn.microsoft.com/en-us/windows/package-manager/package/repository)).
- **Assinar não é opcional (corrigido pelo red team, RT-05).** Com o [Smart App Control](https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/overview) ligado, padrão em instalações limpas do Windows 11, app sem assinatura e sem reputação é **bloqueado**, sem botão "executar mesmo assim".
- **Caminho recomendado:** SignPath (grátis, open source) + winget. A Microsoft Store fica como teste, porque um app com serviço SYSTEM e escrita no hosts tem chance de não passar na política da Store (**não verificado**).

## 7. Tauri 2: reaproveitar o que já existe

A lógica do Zen (`nucleo/`: stats, trechos, config, hosts) é JS puro, sem GNOME, já testada. O Tauri 2 deixa essa mesma lógica rodar na janelinha:

- **Bandeja:** feature `tray-icon`, `TrayIconBuilder`, eventos de clique ([doc](https://v2.tauri.app/learn/system-tray/)).
- **Janela perto do ícone:** `tauri-plugin-positioner` com `TrayCenter` / `TrayBottomCenter` ([doc](https://v2.tauri.app/plugin/positioner/)).
- **O contador mora no processo residente, não na webview (RT-03).** `trechos.js` guarda estado e precisa ouvir cada evento em tempo real. Portar `trechos.js` e `stats.js` pra Rust (pouco código), com os testes atuais virando vetores compartilhados. A webview só desenha.
- **Segurança da webview (RT-11):** permissões mínimas do Tauri, CSP estrita, nada carregado da internet, nome de site sempre como texto (nunca HTML).
- **Memória:** o WebView2 parado usa vários processos (~80 a 160 MB em blogs, **não verificado**). A Microsoft recomenda suspender quando escondido ([performance](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/performance)). **Decisão:** a janela só existe enquanto o menu está aberto. O processo residente é Rust puro (bandeja + eventos + relógio), e a webview nasce no clique e morre ao fechar.
- **Instalar o serviço junto:** binário extra (`externalBin`) + ganchos do instalador NSIS (`sc create` / `sc start` / `sc stop` / `sc delete`), instalação per-machine. Atenção: binário rodando não é substituído na reinstalação, e o erro é silencioso ([issue 15134](https://github.com/tauri-apps/tauri/issues/15134)). O gancho de PREINSTALL precisa parar o serviço antes.

## Ciclo de vida e ambientes

Acrescentado depois do red team (RT-13):

- **Desinstalar limpo:** tirar o bloco do hosts, o serviço e qualquer política que o app gravou. Preservar valores que já existiam antes (máquina corporativa com GPO).
- **Máquina corporativa sem admin:** não instala. Dizer isso na página.
- **Windows em modo S:** só instala app da Store. Fora da v1.
- **Windows on ARM:** precisa de build `aarch64` do app e do serviço.
- **WSL2:** gera o próprio `/etc/hosts` só na partida. O bloqueio não vale dentro do WSL (aceito).
- **Fuso e horário de verão:** o corte do dia usa o horário local, igual ao Linux (os testes já rodam com `TZ=America/Sao_Paulo`).

## Riscos que podem nos fazer errar

1. **Achar que o ícone aparece sozinho.** Ele nasce escondido e não há API pra fixar.
2. **Achar que gravar o hosts basta.** Falta limpar o cache, e aba já aberta segura a conexão.
3. **Defender ou antivírus restaurarem o hosts**, ou o winget marcar como PUA.
4. **Pipe mal protegido vira escalada de privilégio:** qualquer processo escreveria no hosts como SYSTEM.
5. **Achar que precisa de política no navegador.** O Chrome lê o hosts antes do DNS seguro. O risco real é o Firefox com TRR já ligado, que só pega depois de reiniciar.
6. **DNS criptografado fora do navegador** (VPN, apps próprios, "DNS seguro" de antivírus) contorna o hosts. O plano só cobre navegadores.
7. **Tratar a assinatura como acabamento.** Sem ela, o Smart App Control bloqueia. Pessoa física no Brasil não usa o Artifact Signing: o caminho é SignPath ou OV.
11. **Deixar a espera de 60 s só na interface.** Quem fala direto com o serviço pula o atrito.
8. **WebView2 sempre aberta** contradiz o "quase zero recurso".
9. **Gravar depois de retornar do `WM_ENDSESSION`.** O processo pode morrer no meio.
10. **`EVENT_OBJECT_NAMECHANGE` sem filtro** mata o "quase zero CPU".
