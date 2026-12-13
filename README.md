<div align="center">

<img src="docs/img/zen.svg" width="96" alt="O Zen, uma florzinha coral de olhos">

# Zen

**Instagram trancado enquanto você trabalha.**

Uma florzinha na barra do seu Linux, Mac ou Windows. Um clique tranca Instagram, TikTok e YouTube no computador inteiro e conta quanto tempo você focou de verdade.

[![testes](https://github.com/luizporto-ai/zen/actions/workflows/testes.yml/badge.svg)](https://github.com/luizporto-ai/zen/actions/workflows/testes.yml)
![GNOME 46](https://img.shields.io/badge/GNOME-46-FF6B4A?logo=gnome&logoColor=white)
![Ubuntu 24.04](https://img.shields.io/badge/Ubuntu-24.04-FF6B4A?logo=ubuntu&logoColor=white)
![macOS 13+ beta](https://img.shields.io/badge/macOS-13%2B%20beta-FF6B4A?logo=apple&logoColor=white)
![Windows 10 e 11 beta](https://img.shields.io/badge/Windows-10%20e%2011%20beta-FF6B4A?logo=windows&logoColor=white)
[![Licença MIT](https://img.shields.io/badge/licen%C3%A7a-MIT-1b1b1d)](LICENSE)

[**Site**](https://flint.app.br/zen/) · [Instalar](#instalar) · [Como funciona](#como-funciona) · [Perguntas](#perguntas)

<a href="https://flint.app.br/zen/"><img src="docs/img/hero.png" alt="O site do Zen: o Zen se apresenta e o título diz que o Instagram fica trancado até você terminar" width="820"></a>

</div>

## Por que existe

Você abre o computador pra trabalhar e, sem perceber, está no Reels. Bloqueador de extensão de navegador resolve só naquele navegador, e desligar é um clique. O Zen tranca no sistema inteiro e coloca um amigo no caminho quando você tenta destrancar.

A sensação de foco mente. Num estudo do METR (2025), 16 devs experientes acharam que tinham ficado mais rápidos e o relógio mostrou o contrário. Por isso o Zen não pergunta como foi o seu dia: ele conta.

## O que ele faz

- 🔒 **Modo Code:** um clique tranca Instagram, TikTok e YouTube no **PC inteiro**, em qualquer navegador ou app.
- 🌸 **O Zen segura a vontade:** pra desligar, ele pergunta se isso vai te ajudar, depois pede 60 segundos de respiro.
- ⏱️ **Foco real:** ligou, o relógio corre, em qualquer app (terminal, editor, WhatsApp Web, o que for). 5 minutos sem mexer no PC e o Modo Code desliga sozinho.
- 📊 **Stats:** dia, semana e mês, com comparação com o período anterior e o tempo por app.
- ➕ **Seus sites:** adicione qualquer site na aba Bloqueios.
- 🪶 **Leve:** nenhuma conta, nada sai do seu computador. No Linux não roda nenhum processo extra; no Mac e no Windows, um app de bandeja que só acorda a cada 15 s com o Modo Code ligado.

<div align="center">
<img src="docs/img/conversa.png" alt="Conversa com o Zen: você pede pra desligar e ele pergunta se isso vai te ajudar" width="820">
<br><br>
<img src="docs/img/galeria.png" alt="O painel do Zen: Modo Code ligado, o Zen pedindo 60 segundos antes de desligar, e a aba Stats da semana" width="820">
</div>

## Instalar

### Linux

Precisa do **Ubuntu 24.04** (ou outra distro com **GNOME 46** no Wayland), `git`, `python3` e `curl`.

```bash
git clone https://github.com/luizporto-ai/zen
cd zen
./instalar.sh
```

O instalador pede a sua senha uma vez. Depois:

1. **Sai e entra de novo na sessão.** O GNOME só carrega extensão nova depois do login.
2. **Fecha e abre o navegador**, pra ele ler a regra que desliga o "DNS seguro".

A florzinha aparece na barra de cima. Clica nela, liga o Modo Code e pronto.

### Mac (beta)

Precisa do **macOS 13 (Ventura) ou mais novo**, Apple Silicon ou Intel, e das **Command Line Tools** da Apple (o instalador abre o instalador delas se faltar). O mesmo comando:

```bash
git clone https://github.com/luizporto-ai/zen
cd zen
./instalar.sh
```

O app é compilado aí mesmo, no seu Mac, a partir do código que você acabou de baixar. Por isso não precisa de conta paga da Apple nem aparece aviso de "desenvolvedor não identificado". O instalador pede a senha do Mac uma vez e a florzinha aparece na barra de cima, perto do relógio.

- **Clique** abre o painel. **Clique direito** abre o menu (Sair, Iniciar com o Mac, esconder o tempo da barra).
- **Mac com notch e barra cheia** pode esconder o ícone. `⌃⌥⌘V` abre o painel do mesmo jeito.
- **Nenhuma permissão** é pedida: o Mac só precisa saber se você mexeu no mouse ou no teclado, e isso é livre.
- **Firefox com DNS seguro ligado:** o instalador avisa. Feche e abra o Firefox depois de ligar o Modo Code.

É beta porque quem escreveu não tem um Mac. O app é compilado, assinado e testado a cada mudança em Macs do GitHub (macOS 15 e 26), inclusive instalando de verdade, bloqueando um site e desinstalando. O que só dá pra ver com gente olhando está no [checklist de teste](docs/estudos/macos-visual.md#checklist-pra-quem-tem-um-mac). Testou? Conta como foi numa [issue "Teste no Mac"](https://github.com/luizporto-ai/zen/issues/new?template=teste-no-mac.md).

### Windows (beta)

Precisa do **Windows 10 ou 11** e de uma conta que possa virar administrador. No PowerShell (ou no Terminal):

```powershell
git clone https://github.com/luizporto-ai/zen
cd zen
.\instalar.cmd
```

Sem `git`? Baixe o ZIP (botão verde **Code → Download ZIP**), extraia e dê dois cliques em `instalar.cmd`.

O app é compilado aí mesmo, no seu PC, com o compilador que já vem no Windows (.NET Framework 4.8). Não precisa instalar nada, nem baixar programa sem assinatura. O Windows pede permissão de administrador uma vez, pra instalar o serviço que escreve no hosts.

- **A florzinha nasce escondida.** O Windows põe todo ícone novo no `^` ao lado do relógio, e só você pode trazer pra barra: arraste ela de lá pra barra uma vez.
- **Clique** abre o painel. **Clique direito** tem Abrir e Sair. Ele abre sozinho com o Windows.
- **Firefox com DNS seguro ligado:** o Zen avisa na hora de ligar. Feche e abra o Firefox. Chrome e Edge leem o hosts antes do DNS seguro e pegam o bloqueio sem nada.
- **"Controle inteligente de aplicativos" no modo de bloqueio** (Windows 11) não deixa rodar programa sem assinatura paga, nem o compilado na própria máquina. O instalador confere e avisa. Uma versão assinada vem depois.

É beta pelo mesmo motivo do Mac: o app é compilado e testado a cada mudança em máquinas Windows do GitHub (Windows Server 2022 e 2025), inclusive instalando de verdade, bloqueando um site, simulando o antivírus restaurando o hosts e desinstalando. O painel é desenhado em PNG no teste pra conferir o visual. Testou no seu PC? Conta como foi numa issue.

### Desinstalar

Linux e Mac:

```bash
./desinstalar.sh
```

Windows: `.\desinstalar.cmd` na pasta do projeto, ou em **Configurações → Aplicativos → Zen (beta) → Desinstalar**.

Tira o bloqueio, a extensão (ou o app), o ajudante e as regras. O seu histórico fica guardado: `~/.local/share/zen/` no Linux, `~/Library/Application Support/Zen/` no Mac e `%LOCALAPPDATA%\Zen` no Windows.

## Como funciona

| Peça | O que faz |
|---|---|
| **Bloqueio** | Escreve um bloco no `/etc/hosts` apontando os sites pra `0.0.0.0`. Quem escreve é um ajudante pequeno (`zen-hosts`), chamado pelo `pkexec`, que só mexe entre `# >>> zen` e `# <<< zen` e valida cada domínio. |
| **DNS seguro** | Firefox e Chrome podem perguntar o endereço por fora do sistema e furar o hosts. O instalador desliga isso pelas políticas oficiais dos dois navegadores. |
| **Foco real** | Com o Modo Code ligado, todo o tempo conta, seja qual for a janela. Se o PC ficar 5 min sem mouse nem teclado, o relógio para no último movimento e o Modo Code desliga sozinho (os sites soltam 1 min depois, quando o ajudante aceita). Tela bloqueada e suspensão também param o relógio. |
| **Leveza** | Nada fica checando de tempos em tempos. Cada mudança chega por aviso do GNOME. O único relógio fixo atualiza o número da barra 1 vez por minuto, só com o modo ligado. |
| **Seus dados** | `config.json`, `estado.json`, `foco.jsonl` e `aberto.json` (o retrato do trecho em andamento) em `~/.local/share/zen/`. Sem servidor, sem analytics. |

### Personalizar

Edite `~/.local/share/zen/config.json` e saia e entre na sessão:

```json
{
  "apps": [{ "classe": "jetbrains-idea", "nome": "IntelliJ" }, { "classe": "code", "nome": "VS Code" }],
  "minutosAteDesligar": 5
}
```

- `apps`: só dá nome ao app nas Stats (tudo conta, esteja na lista ou não). A classe da janela aparece no Looking Glass (`Alt+F2`, digite `lg`, aba Windows).
- `minutosAteDesligar`: quanto tempo parado até o Modo Code desligar sozinho (mínimo 2).
- `sites`: a lista de bloqueio (mais fácil mexer pela aba Bloqueios).

## Perguntas

<details>
<summary><b>Dá pra burlar?</b></summary>

Dá. Quem usa o terminal com `sudo` consegue apagar o bloqueio na mão. O Zen não é uma prisão: ele coloca atrito no caminho, e na maioria das vezes esse atrito basta pra vontade passar.
</details>

<details>
<summary><b>Por que não consigo tirar um site com o modo ligado?</b></summary>

Porque seria um atalho pra pular as perguntas do Zen. Adicionar pode, tirar só com o modo desligado.
</details>

<details>
<summary><b>Uma aba do Instagram que já estava aberta continua funcionando.</b></summary>

O navegador guarda o endereço por um tempo e mantém a conexão viva. Recarregue a aba e o bloqueio pega.
</details>

<details>
<summary><b>E se eu desligar o PC com o modo ligado?</b></summary>

O bloqueio continua depois de religar, de propósito: desligar o PC não vira atalho pra escapar do Zen. O tempo de foco também fica salvo. Quando o sistema avisa que vai desligar, o trecho é gravado na hora. De garantia, ele grava um retrato a cada minuto, então no pior caso você perde 1 minuto.
</details>

<details>
<summary><b>O ajudante com root é seguro?</b></summary>

Ele faz poucas coisas: `on <domínios>`, `pedir-off`, `off` e `status`. A espera do Zen mora aqui dentro: o `off` só é aceito entre 55 s e 10 min depois de um `pedir-off`, então chamar o ajudante direto pelo terminal também espera. Cada domínio passa por validação, e o que mantém o sistema seguro **nunca** é bloqueado, venha o pedido de onde vier: atualizações do Linux, Windows e Apple, certificados de HTTPS, relógio, antivírus, atualização dos navegadores e os repositórios que o seu próprio PC usa (lidos na hora das fontes do apt, Flatpak e fwupd). Confira com `zen-hosts checar security.ubuntu.com`. Além disso, o resto do `/etc/hosts` nunca é tocado e a escrita é atômica. No Linux, a regra do polkit libera sem senha só pro usuário logado na frente do computador. No Mac, uma regra do `sudo` (validada com `visudo` antes de entrar no lugar) libera só esse arquivo, só pra quem instalou. O código é curto (cerca de 240 linhas, boa parte é a lista de protegidos), em [`ajudante/zen-hosts`](ajudante/zen-hosts).
</details>

<details>
<summary><b>Como é por dentro no Mac e no Windows?</b></summary>

No Mac, um app de barra em Swift e o mesmo ajudante em python, liberado por uma regra do `sudo` só pra ele. No Windows, um app de bandeja em C# e um serviço do Windows que é o único que escreve no hosts; o app fala com ele por um named pipe que só o usuário que instalou abre, e a espera de 60 s mora no serviço. Se um antivírus restaurar o hosts com o modo ligado, o serviço regrava o bloco. Antes de escrever código, estudamos como cada sistema funciona e pusemos um revisor pra derrubar o estudo: está tudo em [`docs/estudos/`](docs/estudos/).
</details>

## Roteiro

- [x] Modo Code com bloqueio no sistema inteiro
- [x] Atrito pra desligar (pergunta + 60 s)
- [x] Foco real e Stats de dia, semana e mês
- [ ] GNOME 47 e 48
- [ ] Modo travado por tempo (25, 50 ou 90 min sem volta)
- [x] Mac, em beta ([estudo + red team](docs/estudos/))
- [x] Windows, em beta
- [ ] Versão assinada pro Windows (sem depender do compilador local)

## Contribuir

```bash
npm test          # testes da lógica (node 22)
npm run check     # sintaxe de todos os arquivos da extensão
npm run vetores   # mexeu no nucleo/? regera os vetores que o Windows confere
```

No Windows, `powershell -ExecutionPolicy Bypass -File win\build.ps1 saida -Testes` compila tudo e `saida\ZenAutoteste.exe testes\vetores.json retratos` confere o núcleo em C# contra o do JS e desenha as telas.

A lógica que dá pra testar sem GNOME mora em `zen@flint.app.br/nucleo/`. Mudou o código da extensão? No Wayland, só saindo e entrando na sessão pra ver. Erros aparecem em `journalctl --user -b -o cat /usr/bin/gnome-shell | grep zen`.

Issues e pull requests são bem-vindos, em português ou inglês.

## Licença

[MIT](LICENSE). Feito no Brasil por [Luiz Porto](https://github.com/luizporto-ai).
