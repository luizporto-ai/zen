import { test } from 'node:test';
import assert from 'node:assert/strict';
import { zenSvg, CARAS, SELO, CORAL } from '../zen@flint.app.br/nucleo/zen-svg.js';

test('a flor é um caminho fechado', () => {
  assert.match(SELO, /^M[\d.]+,[\d.]+Q.*Z$/);
});

test('toda cara vira um SVG completo, com a flor coral', () => {
  for (const cara of ['foco', 'duvida', 'triste', 'dorme', 'pisca']) {
    assert.ok(CARAS[cara], cara);
    const svg = zenSvg(cara);
    assert.ok(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg"'), cara);
    assert.ok(svg.includes(SELO) && svg.includes(CORAL) && svg.endsWith('</svg>'), cara);
  }
});

test('cara desconhecida dá erro', () => {
  assert.throws(() => zenSvg('feliz'), /cara desconhecida/);
});
