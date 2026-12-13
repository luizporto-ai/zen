import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nomeDoApp, appAgora, Contador, isoLocal, paraLinha, recuperar } from '../zen@flint.app.br/nucleo/trechos.js';
import { PADRAO } from '../zen@flint.app.br/nucleo/config.js';

const ATIVO = { ligado: true, ativo: true, travado: false, dormindo: false, janela: { classe: 'jetbrains-idea', titulo: 'Main.java' } };

test('com o Modo Code ligado conta qualquer janela, sem exceção', () => {
  assert.equal(appAgora({ ...ATIVO, janela: { classe: 'firefox_firefox', titulo: 'WhatsApp' } }, PADRAO), 'Navegador');
  assert.equal(appAgora({ ...ATIVO, janela: { classe: 'org.gnome.Nautilus', titulo: 'Downloads' } }, PADRAO), 'Nautilus');
  assert.equal(appAgora({ ...ATIVO, janela: null }, PADRAO), 'Área de trabalho');
});

test('nomeDoApp dá nome bonito pra cada janela (é o que aparece nas Stats)', () => {
  assert.equal(nomeDoApp({ classe: 'jetbrains-idea-ce', titulo: 'x' }, PADRAO), 'IntelliJ');
  assert.equal(nomeDoApp({ classe: 'Code', titulo: 'x' }, PADRAO), 'VS Code');
  assert.equal(nomeDoApp({ classe: 'Google-chrome', titulo: 'GitHub' }, PADRAO), 'Navegador');
  assert.equal(nomeDoApp({ classe: 'slack', titulo: '' }, PADRAO), 'Slack');
  assert.equal(nomeDoApp({ classe: 'obsidian_obsidian', titulo: '' }, PADRAO), 'Obsidian');
  assert.equal(nomeDoApp({ classe: '', titulo: 'x' }, PADRAO), 'Área de trabalho');
  assert.equal(nomeDoApp(null, PADRAO), 'Área de trabalho');
});

test('appAgora só para com modo desligado, PC parado, tela travada ou suspensão', () => {
  assert.equal(appAgora(ATIVO, PADRAO), 'IntelliJ');
  assert.equal(appAgora({ ...ATIVO, ligado: false }, PADRAO), null);
  assert.equal(appAgora({ ...ATIVO, ativo: false }, PADRAO), null);
  assert.equal(appAgora({ ...ATIVO, travado: true }, PADRAO), null);
  assert.equal(appAgora({ ...ATIVO, dormindo: true }, PADRAO), null);
});

test('Contador fecha o trecho quando para de contar', () => {
  const c = new Contador();
  assert.equal(c.atualizar('IntelliJ', 0), null);
  assert.equal(c.segundosAbertos(45_000), 45);
  assert.deepEqual(c.atualizar(null, 60_000), { inicio: 0, fim: 60_000, app: 'IntelliJ', seg: 60 });
  assert.equal(c.segundosAbertos(70_000), 0);
});

test('trocar de app fecha um trecho e abre outro', () => {
  const c = new Contador();
  c.atualizar('IntelliJ', 0);
  assert.deepEqual(c.atualizar('kitty', 30_000), { inicio: 0, fim: 30_000, app: 'IntelliJ', seg: 30 });
  assert.deepEqual(c.aberto, { inicio: 30_000, app: 'kitty' });
});

test('mesmo app não fecha nada', () => {
  const c = new Contador();
  c.atualizar('IntelliJ', 0);
  assert.equal(c.atualizar('IntelliJ', 1_000), null);
  assert.equal(c.aberto.inicio, 0);
});

test('ficar parado recua o fim para o último movimento', () => {
  const c = new Contador();
  c.atualizar('IntelliJ', 0);
  assert.deepEqual(c.atualizar(null, 400_000, 220_000), { inicio: 0, fim: 220_000, app: 'IntelliJ', seg: 220 });
});

test('trecho curto é descartado', () => {
  const c = new Contador();
  c.atualizar('IntelliJ', 0);
  assert.equal(c.atualizar(null, 5_000), null);
  assert.equal(c.aberto, null);
});

test('isoLocal e paraLinha gravam com o fuso de Brasília', () => {
  const ms = Date.UTC(2026, 11, 8, 15, 0, 0);
  assert.equal(isoLocal(ms), '2026-12-08T12:00:00-03:00');
  assert.equal(paraLinha({ inicio: ms, fim: ms + 60_000, app: 'kitty', seg: 60 }),
    '{"inicio":"2026-12-08T12:00:00-03:00","fim":"2026-12-08T12:01:00-03:00","app":"kitty","seg":60}');
});

test('recuperar transforma o trecho salvo antes do desligamento em trecho fechado', () => {
  assert.deepEqual(recuperar({ inicio: 0, fim: 120_000, app: 'IntelliJ' }), { inicio: 0, fim: 120_000, app: 'IntelliJ', seg: 120 });
});

test('recuperar ignora o que não serve', () => {
  assert.equal(recuperar(null), null);
  assert.equal(recuperar({ inicio: 0, fim: 5_000, app: 'kitty' }), null);
  assert.equal(recuperar({ inicio: 10, fim: 0, app: 'kitty' }), null);
  assert.equal(recuperar({ inicio: 'x', fim: 60_000, app: 'kitty' }), null);
  assert.equal(recuperar({ inicio: 0, fim: 60_000 }), null);
});
