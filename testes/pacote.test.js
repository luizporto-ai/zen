import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { gerar } from '../scripts/empacotar-nucleo.mjs';
import * as stats from '../zen@flint.app.br/nucleo/stats.js';
import { SELO } from '../zen@flint.app.br/nucleo/zen-svg.js';

// roda o pacote como o JavaScriptCore roda: script solto, sem módulos, sem nada do node
function contexto() {
  const ctx = vm.createContext({});
  vm.runInContext(gerar(), ctx);
  return (nome, ...args) => JSON.parse(vm.runInContext(`VF.chamar(${JSON.stringify(nome)}, ${JSON.stringify(JSON.stringify(args))})`, ctx)).v;
}

test('o pacote no repo está atualizado (rode npm run pacote)', () => {
  assert.equal(readFileSync(new URL('../mac/Recursos/nucleo.js', import.meta.url), 'utf8'), gerar());
});

test('o pacote não tem import nem export', () => {
  assert.doesNotMatch(gerar(), /^\s*(import|export)\b/m);
});

test('resumo pela ponte dá o mesmo que os módulos', () => {
  const chamar = contexto();
  const linhas = '{"inicio":"2026-12-09T09:00:00-03:00","fim":"2026-12-09T10:30:00-03:00","app":"VS Code","seg":5400}';
  const agora = new Date('2026-12-09T18:00:00-03:00').getTime();
  assert.deepEqual(chamar('resumo', linhas, 'semana', agora), JSON.parse(JSON.stringify(stats.resumo(stats.lerTrechos(linhas), 'semana', agora))));
  assert.equal(chamar('duracao', 5400), '1h 30m');
  assert.equal(chamar('selo'), SELO);
});

test('contador pela ponte: conta tudo, fecha trecho e vira linha do foco.jsonl', () => {
  const chamar = contexto();
  const cfg = chamar('configurar', { minutosAteDesligar: 7 });
  assert.equal(cfg.minutosAteDesligar, 7);
  const s = { ligado: true, ativo: true, travado: false, dormindo: false, janela: { classe: 'com.microsoft.VSCode', nome: 'Code' } };
  assert.equal(chamar('atualizar', s, 0), null);
  assert.equal(chamar('segundosAbertos', 90_000), 90);
  assert.deepEqual(chamar('aberto', 90_000), { inicio: 0, fim: 90_000, app: 'VS Code' });
  const fechou = chamar('atualizar', { ...s, janela: { classe: 'net.whatsapp.WhatsApp', nome: 'WhatsApp' } }, 120_000);
  assert.deepEqual(fechou, { inicio: 0, fim: 120_000, app: 'VS Code', seg: 120 });
  const parado = chamar('atualizar', { ...s, ativo: false }, 600_000, 300_000);
  assert.deepEqual(parado, { inicio: 120_000, fim: 300_000, app: 'WhatsApp', seg: 180 });
  assert.match(chamar('paraLinha', parado), /"app":"WhatsApp","seg":180/);
});

test('bloqueio pela ponte: normaliza, expande e acha o bloco', () => {
  const chamar = contexto();
  assert.equal(chamar('normalizar', 'https://www.Instagram.com/reels/'), 'www.instagram.com');
  assert.equal(chamar('normalizar', 'não é site'), null);
  assert.deepEqual(chamar('expandir', ['x.com']), ['x.com', 'www.x.com']);
  assert.equal(chamar('temBloco', 'a\n# >>> zen\n'), true);
});

test('função desconhecida na ponte dá erro claro', () => {
  const chamar = contexto();
  assert.throws(() => chamar('apagarTudo'), /desconhecida apagarTudo/);
});
