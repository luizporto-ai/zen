// Normaliza o que o usuário digita e expande a lista de sites para o bloco do /etc/hosts.
// O hosts não aceita curinga: quem bloqueia x.com precisa listar www.x.com também.

export const INICIO = '# >>> zen';

const HOST = /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
const SEGUNDO_NIVEL = ['com', 'net', 'org', 'gov', 'edu'];

export function normalizar(entrada) {
  const d = String(entrada ?? '').trim().toLowerCase()
    .replace(/^[a-z]+:\/\//, '')
    .replace(/[/?#].*$/, '')
    .replace(/:\d+$/, '')
    .replace(/\.$/, '');
  return HOST.test(d) ? d : null;
}

// x.com e folha.com.br são raiz; m.tiktok.com e www.x.com não
function ehRaiz(d) {
  const p = d.split('.');
  return p.length === 2 || (p.length === 3 && SEGUNDO_NIVEL.includes(p[1]) && p[2].length === 2);
}

export function expandir(sites) {
  const saida = [];
  for (const s of sites) {
    const d = normalizar(s);
    if (!d) continue;
    for (const x of ehRaiz(d) ? [d, `www.${d}`] : [d])
      if (!saida.includes(x)) saida.push(x);
  }
  return saida;
}

export const temBloco = (texto) => String(texto ?? '').split('\n').some((l) => l.trim() === INICIO);
