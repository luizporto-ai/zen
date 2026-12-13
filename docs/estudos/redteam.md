# Red team dos estudos

09/12/2026. Revisão hostil dos três estudos ([README.md](README.md), [windows.md](windows.md), [macos.md](macos.md)) feita por um agente Claude que **não participou da pesquisa** e recebeu a ordem de derrubá-los.

Método:

- leu o código atual da extensão (`nucleo/*.js`, `extension.js`, `menu.js`, `ajudante/zen-hosts`);
- conferiu as afirmações centrais nas fontes primárias: código do Chromium (`net/dns/host_resolver_manager.cc`), `StaticPrefList.yaml` do Firefox, Microsoft Learn (área de notificação, assinatura, Smart App Control, critérios de software indesejado do Defender), documentação da Apple (FamilyControls) e o GitHub do Tauri.

**CONFIRMADO** = verificado numa fonte. **PLAUSÍVEL** = raciocínio sem fonte. A coluna "Resposta" diz o que fizemos com cada achado.

## Veredito

Os estudos são sérios e acertam quase tudo o que citam. Mas três coisas mudam o plano:

1. **A premissa "o DNS seguro do navegador ignora o hosts" está errada pro Chrome e meio certa pro Firefox.** As políticas no registro, que custam o aviso de "gerenciado" e o risco de o Defender classificar o app como indesejado, provavelmente não precisam existir.
2. **A arquitetura punha o `nucleo/` dentro de uma webview que morre ao fechar**, só que o contador de foco precisa rodar o tempo todo.
3. **O furo mais barato não depende do sistema:** mexer na lista ou mandar `off` direto pro ajudante, pulando a espera.

## Achados

| ID | Sev. | Onde | O estudo dizia | O problema | Fonte | Status | Resposta |
|---|---|---|---|---|---|---|---|
| RT-01 | crítico | windows §4, macos §5 | Sem política, "o navegador pergunta direto pra um servidor e ignora o hosts" | **Chrome:** o resolvedor põe a etapa `HOSTS` antes de qualquer `SECURE_DNS`, então consulta o hosts mesmo com DNS seguro no modo `secure`. **Firefox:** com o TRR (DNS seguro) ligado, o hosts é lido uma vez só, quando o TRR liga. Domínio que entra depois só vale depois de reiniciar o Firefox | [host_resolver_manager.cc](https://chromium.googlesource.com/chromium/src/+/main/net/dns/host_resolver_manager.cc), [StaticPrefList.yaml](https://github.com/mozilla-firefox/firefox/blob/main/modules/libpref/init/StaticPrefList.yaml) | CONFIRMADO (código). Edge, Brave e Firefox no Windows: PLAUSÍVEL | **Aceito.** Estudos corrigidos: política deixa de ser padrão, vira teste. Firefox: detectar TRR e pedir reinício |
| RT-02 | alto | windows §4 | Risco da política é só o aviso "gerenciado" | Os critérios da Microsoft tratam como indesejado o software que "impede ou limita você de ver ou mudar configurações do navegador". Política travada se encaixa | [Critérios do Defender](https://learn.microsoft.com/en-us/defender-xdr/criteria) | Texto CONFIRMADO. Detecção PLAUSÍVEL | **Aceito.** Sem política por padrão. Se precisar, vira opção explícita, removida no desinstalar |
| RT-03 | crítico | README, arquitetura | `nucleo/` em JS na janelinha; residente é Rust puro; webview morre ao fechar | O `Contador` (`trechos.js`) guarda estado e precisa receber cada troca de janela, cada "parado" e cada suspensão, em tempo real. Com a webview morta, ninguém conta | `nucleo/trechos.js` | CONFIRMADO | **Aceito.** Contador e stats vão pro processo residente (portados pra Rust, com os testes atuais virando vetores compartilhados). A webview fica só com a interface |
| RT-04 | alto | windows §3 vs. produto | O pipe não aceita lista | Dizia que hoje dá pra tirar site com o modo ligado em 10 s. E que "lista só em arquivo de admin" quebra a aba Bloqueios no Windows | `extension.js`, `menu.js` | **Parcialmente errado** | A interface já impede tirar site com o modo ligado ([`menu.js:265`](../../zen@flint.app.br/menu.js)). Mas a outra metade procede: a espera de 60 s mora na interface, e quem chama o ajudante direto pula ela. **Aceito:** nos ports, a espera e a regra "só adiciona com modo ligado" moram no serviço/daemon, e a lista vai pelo pipe/XPC validada |
| RT-05 | alto | README, windows §6 | Assinar é opcional, só tira o aviso | Com o Smart App Control ligado (padrão em instalações limpas do Windows 11), app sem assinatura e sem reputação é **bloqueado**, sem botão "executar mesmo assim" | [Smart App Control](https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/overview) | CONFIRMADO | **Aceito.** Assinatura (SignPath ou OV) vira requisito da v1 no Windows |
| RT-06 | médio | windows §1 | A página da Microsoft prova que o ícone nasce escondido no Windows 11 | A página fala do Windows 7. O comportamento no 11 vem de fórum, e um moderador do Microsoft Q&A diz que app atualizado volta a ficar escondido | [Notification area](https://learn.microsoft.com/en-us/windows/win32/shell/notification-area), [MS Q&A](https://learn.microsoft.com/en-us/answers/questions/5600219/other-system-tray-icons-constantly-having-to-activ) | Citação CONFIRMADA. Reset PLAUSÍVEL | **Aceito.** Citação corrigida. Mostrar o tutorial de fixar também depois de cada update. Manter o caminho do exe estável |
| RT-07 | médio | macos §2 | Private Relay é o maior ponto cego | O Private Relay exige iCloud+ (pago). Há relato de Safari ignorando o hosts sem Relay | [MacRumors](https://forums.macrumors.com/threads/safari-ignoring-hosts-file.2445512), [Apple Forums](https://developer.apple.com/forums/thread/722315) | PLAUSÍVEL | **Aceito.** Teste do Safari com e sem Relay, e em janela privada |
| RT-08 | médio | macos §5 | Política obrigatória do Chrome só com perfil | O daemon (root) poderia gravar em `/Library/Managed Preferences`, mas isso não é documentado | [Chromium](https://www.chromium.org/administrators/mac-quick-start/) | PLAUSÍVEL | Só testar se o RT-01 falhar no Mac |
| RT-09 | médio | windows §3 | DACL só pra INTERACTIVE | INTERACTIVE inclui todos os logados (troca rápida, RDP). O hosts é da máquina inteira: o Modo Code do usuário A bloqueia o B. Cliente deve conectar com `SECURITY_SQOS_PRESENT \| SECURITY_IDENTIFICATION` e conferir o servidor | n/d | PLAUSÍVEL | **Aceito.** Estado com dono: só quem ligou desliga. Cuidados do cliente anotados |
| RT-10 | médio | windows §3, macos §4, **Linux** | O pior caso é "escrever no hosts como SYSTEM" | Só dá pra gravar `0.0.0.0`, então não sequestra DNS. Mas qualquer processo do usuário pode bloquear domínio de atualização ou de antivírus, o que a Microsoft chama de manipulação de DNS. **No Linux isso já vale hoje** | `ajudante/zen-hosts`, [Critérios](https://learn.microsoft.com/en-us/defender-xdr/criteria) | CONFIRMADO | **Aceito.** Lista de domínios proibidos no ajudante (Microsoft, Windows Update, Apple, Mozilla, Google APIs, antivírus). Entra também na versão Linux |
| RT-11 | médio | README | Silêncio sobre a webview | Um comando do Tauri exposto ao JS é a ponte até o ajudante. Um XSS (nome de site como HTML) chega lá | n/d | PLAUSÍVEL | **Aceito.** Permissões mínimas, CSP estrita, nada remoto, texto sempre escapado |
| RT-12 | médio | README, windows §7 | Webview nasce no clique "sem custo" | Criar WebView2/WKWebView a cada clique tem latência (não medida). Com o ícone no "^", a posição do ícone aponta pro menu que já fechou | n/d | PLAUSÍVEL | **Aceito como teste.** Plano B: menu nativo pra ligar/desligar e webview só pras Stats |
| RT-13 | médio | ausente | n/d | Faltava: desinstalar limpo preservando políticas corporativas, máquina corporativa sem admin, Windows em modo S, Windows on ARM, WSL2, fuso e horário de verão | n/d | PLAUSÍVEL | **Aceito.** Seção "Ciclo de vida e ambientes" nos dois estudos |

## Furos de bloqueio (bypass)

Como o próprio usuário, às 23h querendo Reels, burlaria.

| Furo | SO | Tempo | Coberto antes? | Mitigação barata |
|---|---|---|---|---|
| Tirar o site da lista com o modo ligado | todos | 10 s | **sim** no Linux (interface bloqueia) | Nos ports, a regra mora no serviço |
| Mandar `off` direto pro ajudante (pkexec, pipe, XPC), pulando os 60 s | todos | 2 min pra quem sabe | não | A espera mora no serviço/daemon |
| `music.youtube.com` e outros subdomínios fora da lista | todos | 15 s | não | Acrescentar `music.youtube.com` e revisar os subdomínios reais |
| Reels pelo `facebook.com/reel` e pelo Threads | todos | 30 s | não | Pacote opcional "Meta" |
| Espelhos (imginn, picuki, Invidious, Piped, urlebird) | todos | 1 min | não | Lista opcional de espelhos (parcial, nunca completa) |
| Editar o hosts como admin | Win, mac | 1 a 2 min | só no Linux | O serviço vigia o arquivo e regrava com o modo ligado. É o mesmo código da defesa contra o Defender |
| VPN embutida (Opera VPN), extensão de VPN, proxy | Win, mac | 1 a 2 min | parcial | Nenhuma barata pelo hosts. Documentado como limite |
| Firefox aberto antes do Modo Code com DNS seguro ligado | todos | 0 | não | Detectar o TRR e pedir reinício (RT-01) |
| Aba já aberta | todos | 0 | sim | Limpar cache + aviso pra recarregar |
| Safari com Private Relay | mac | 0 | sim (a testar) | Detectar e orientar |
| Desinstalar ou parar o serviço | Win, mac | 2 a 3 min | não | Aceito. O Zen é atrito, não prisão |
| Celular | fora | 0 | n/a | Fora do escopo |

## O que o estudo acertou

- FamilyControls `.individual` só existe em iOS e iPadOS 16.
- A tabela de assinatura confere com o Microsoft Learn: Artifact Signing pra pessoa física só nos EUA e no Canadá, EV sem atalho no SmartScreen desde 2024, Store reassinando o pacote.
- A issue 15134 do Tauri existe e está aberta.
- Os cuidados com o named pipe estão certos: PID falsificável, checar o retorno de `ImpersonateNamedPipeClient`.
- `GetLastInputInfo` por consulta, `WM_ENDSESSION` gravando antes de retornar, filtro no `NAMECHANGE`.
- A disciplina do "não verificado" e a ordem Windows primeiro.

## Correções que viraram tarefa na versão Linux

O red team achou dois problemas que já existem no Linux de hoje:

- [x] Lista de domínios proibidos no `ajudante/zen-hosts` (RT-10): lista fixa por categoria + repositórios lidos do próprio PC (apt, Flatpak, fwupd), comparação por sufixo, `checar` sem root pro menu avisar na hora. Feito em 09/12/2026
- [ ] `music.youtube.com` na lista padrão
