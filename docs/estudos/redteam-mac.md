# Red team do port para Mac (09/12/2026)

Um revisor independente leu o código do Mac (`mac/`, `ajudante/`, instaladores e CI) procurando escalada de privilégio, furo no atrito e bug de Mac real. O que ele achou e o que foi feito:

| ID | Achado | Severidade | Situação |
|---|---|---|---|
| MAC-01 | `/usr/bin/python3` segue o Xcode escolhido; um Xcode.app do próprio usuário deixaria trocar a biblioteca do python e virar root sem senha | Alto | **Corrigido.** O ajudante aponta direto pro python das Command Line Tools, e o instalador recusa se qualquer arquivo delas não for só do root |
| MAC-02 | Com o modo ligado, `on outro-site.com` trocava a lista e soltava o Instagram na hora (vale pro Linux também) | Médio | **Corrigido.** Ligado, o `on` só acrescenta; trocar a lista inteira exige o mesmo pedido válido do `off`. Teste no CI e na suíte |
| MAC-03 | Um script que roda `pedir-off` a cada 5 min deixa um `off` instantâneo sempre à mão | Baixo | **Aceito.** É atrito, não prisão: montar isso dá mais trabalho que resistir ao Reels |
| MAC-04 | Arquivo temporário da regra do sudo ficava numa pasta do usuário entre a validação e a instalação | Médio/baixo | **Corrigido.** Escrito direto em `/etc/sudoers.d/.zen.novo` (do root), validado e movido |
| MAC-05 | O `$` da validação aceitava domínio com `\n` no fim (só linha em branco, sem forjar pedido) | Baixo | **Corrigido** com `fullmatch` |
| MAC-06 | Variáveis de teste (`ZEN_HOSTS`, `_AGORA`, `_FONTES`) seriam lidas por um sudo mal configurado | Baixo | **Corrigido.** Rodando como root, são ignoradas |
| MAC-07 | `on` e `off` quase juntos podiam se atropelar | Baixo | **Corrigido** com trava (`flock`) |
| MAC-08 | Duas cópias abrindo juntas podiam se fechar as duas | Baixo | **Corrigido.** Só a mais nova sai |
| MAC-09 | Desmarcar "Iniciar com o Mac" não descarrega o job da sessão atual | Baixo | **Aceito.** Vale a partir do próximo login, que é o que o menu promete |
| MAC-10 | Se soltar os sites falhasse, a tela dizia "desligado" com tudo trancado | Baixo | **Corrigido.** O Zen avisa |
| MAC-11 | O desinstalador apagaria o hosts até o fim se o bloco estivesse sem a linha final | Baixo | **Corrigido.** Nesse caso ele explica e não apaga |
| MAC-12 | Um teste do CI passava sempre (o runner tem sudo sem senha pra tudo) | Baixo | **Corrigido.** O CI confere a regra no `sudo -l` |

O que o revisor conferiu e achou certo: `-I` no python, escrita atômica com `os.replace` em pasta do root, domínios passados sem shell, `visudo -c` antes de instalar, espera de 55 s a 10 min com o relógio do ajudante, `KeepAlive` que não reabre depois de "Sair", alvo `macos13.0` para Intel e Apple Silicon, painel que recebe teclado sem roubar o foco.
