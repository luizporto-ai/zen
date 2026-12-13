// Junta zen@flint.app.br/nucleo/*.js + mac/ponte.js num arquivo só pro JavaScriptCore do Mac, que não tem módulos.
// O resultado (mac/Recursos/nucleo.js) vai pro repo: quem instala no Mac não precisa de node.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const NUCLEO = new URL('../zen@flint.app.br/nucleo/', import.meta.url);
const ORDEM = ['config.js', 'hosts.js', 'trechos.js', 'stats.js', 'zen-svg.js']; // nenhum importa outro
const PONTE = new URL('../mac/ponte.js', import.meta.url);
const SAIDA = new URL('../mac/Recursos/nucleo.js', import.meta.url);

export function gerar() {
  const nomes = [];
  const partes = ORDEM.map((arq) => {
    const src = readFileSync(new URL(arq, NUCLEO), 'utf8');
    if (/^import\b/m.test(src)) throw new Error(`${arq}: o núcleo não pode importar nada (o pacote não resolve import)`);
    const limpo = src.replace(/^export (const|function|class) (\w+)/gm, (_, tipo, nome) => {
      nomes.push(nome);
      return `${tipo} ${nome}`;
    });
    if (/^\s*export\b/m.test(limpo)) throw new Error(`${arq}: export que o empacotador não entende`);
    return `// ---- ${arq}\n${limpo}`;
  });
  return [
    '// GERADO por scripts/empacotar-nucleo.mjs. Não edite: mude zen@flint.app.br/nucleo/ ou mac/ponte.js e rode npm run pacote.',
    '(() => {',
    "'use strict';",
    ...partes,
    `const VF = { ${nomes.join(', ')} };`,
    '// ---- ponte.js',
    readFileSync(PONTE, 'utf8'),
    'globalThis.VF = VF;',
    '})();',
    '',
  ].join('\n');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) writeFileSync(SAIDA, gerar());
