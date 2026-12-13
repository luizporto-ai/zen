import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizar, expandir, temBloco } from '../zen@flint.app.br/nucleo/hosts.js';
import { mesclar, PADRAO } from '../zen@flint.app.br/nucleo/config.js';

test('normalizar limpa o que o usuário cola', () => {
  assert.equal(normalizar('https://www.Instagram.com/reels/'), 'www.instagram.com');
  assert.equal(normalizar('  x.com  '), 'x.com');
  assert.equal(normalizar('x.com:443'), 'x.com');
  assert.equal(normalizar('x.com.'), 'x.com');
});

test('normalizar recusa o que não é site', () => {
  assert.equal(normalizar('lixo com espaço'), null);
  assert.equal(normalizar('x.com; rm -rf /'), null);
  assert.equal(normalizar(''), null);
  assert.equal(normalizar(undefined), null);
  assert.equal(normalizar('localhost'), null);
});

test('expandir põe www só em domínio raiz e não repete', () => {
  assert.deepEqual(expandir(['x.com', 'x.com']), ['x.com', 'www.x.com']);
  assert.deepEqual(expandir(['folha.com.br']), ['folha.com.br', 'www.folha.com.br']);
  assert.deepEqual(expandir(['m.tiktok.com']), ['m.tiktok.com']);
  assert.deepEqual(expandir(['www.x.com']), ['www.x.com']);
  assert.deepEqual(expandir(['lixo !', 'x.com']), ['x.com', 'www.x.com']);
});

test('temBloco acha o marcador numa linha própria', () => {
  assert.equal(temBloco('127.0.0.1 localhost\n# >>> zen\n0.0.0.0 x.com\n# <<< zen\n'), true);
  assert.equal(temBloco('127.0.0.1 localhost\n'), false);
  assert.equal(temBloco(''), false);
});

test('mesclar usa o padrão no que faltar ou vier errado', () => {
  assert.deepEqual(mesclar(null), PADRAO);
  const m = mesclar({ sites: ['x.com'], minutosAteDesligar: -1, apps: [{ classe: 'kitty' }] });
  assert.deepEqual(m.sites, ['x.com']);
  assert.equal(m.minutosAteDesligar, 5);
  assert.deepEqual(m.apps, []);
  assert.ok(PADRAO.sites.includes('instagram.com'));
});

test('config antiga (minutosParado e palavras) vira a regra nova: 5 min parado desliga', () => {
  const m = mesclar({ minutosParado: 3, palavras: ['github'] });
  assert.equal(m.minutosAteDesligar, 5);
  assert.equal('minutosParado' in m, false);
  assert.equal('palavras' in m, false);
  assert.equal(mesclar({ minutosAteDesligar: 10 }).minutosAteDesligar, 10);
});
