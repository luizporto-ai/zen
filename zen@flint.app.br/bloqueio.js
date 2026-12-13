// Tranca e destranca os sites pelo ajudante root (pkexec + polkit, sem senha pro usuário ativo).
import Gio from 'gi://Gio';
import { expandir, temBloco } from './nucleo/hosts.js';
import { lerCaminho } from './dados.js';

const AJUDANTE = '/usr/local/bin/zen-hosts';

function rodar(args, root = true) {
  return new Promise((resolve, reject) => {
    let proc;
    try {
      proc = Gio.Subprocess.new(root ? ['pkexec', AJUDANTE, ...args] : [AJUDANTE, ...args],
        Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE);
    } catch (e) {
      reject(e);
      return;
    }
    proc.communicate_utf8_async(null, null, (p, res) => {
      try {
        const [, out, err] = p.communicate_utf8_finish(res);
        if (p.get_successful()) resolve(out.trim());
        else reject(new Error((err || out || 'ajudante falhou').trim()));
      } catch (e) {
        reject(e);
      }
    });
  });
}

export const trancar = (sites) => rodar(['on', ...expandir(sites)]);
// desligar tem atrito no próprio ajudante: pedir-off quando a contagem começa, off 60 s depois
export const pedirDesligar = () => rodar(['pedir-off']);
export const destrancar = () => rodar(['off']);
// o motivo pra não bloquear (atualização, certificado, antivírus...) ou null. Só lê, não precisa de root;
// a palavra final é do ajudante na hora do "on", que ignora protegido venha o pedido de onde vier.
export async function protecao(dominio) {
  const linha = await rodar(['checar', dominio], false);
  return linha.startsWith('protegido ') ? linha.split(' ').slice(2).join(' ') : null;
}
// ler o hosts não precisa de root
export const estaTrancado = () => temBloco(lerCaminho('/etc/hosts'));
