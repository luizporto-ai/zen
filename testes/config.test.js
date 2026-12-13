import { test } from 'node:test';
import assert from 'node:assert/strict';
import { PADRAO, PADRAO_MAC, mesclar } from '../zen@flint.app.br/nucleo/config.js';
import { nomeDoApp, appAgora } from '../zen@flint.app.br/nucleo/trechos.js';

const ligado = (classe) => ({ ligado: true, ativo: true, travado: false, dormindo: false, janela: { classe, titulo: '' } });

test('no Mac a classe é o bundle id e dá nome bonito nas Stats', () => {
  const c = mesclar(null, PADRAO_MAC);
  assert.equal(nomeDoApp({ classe: 'com.microsoft.VSCode' }, c), 'VS Code');
  assert.equal(nomeDoApp({ classe: 'com.jetbrains.intellij.ce' }, c), 'JetBrains');
  assert.equal(nomeDoApp({ classe: 'com.apple.Terminal' }, c), 'Terminal');
  assert.equal(nomeDoApp({ classe: 'com.googlecode.iterm2' }, c), 'iTerm');
  assert.equal(nomeDoApp({ classe: 'com.google.Chrome' }, c), 'Navegador');
  assert.equal(nomeDoApp({ classe: 'com.apple.Safari' }, c), 'Navegador');
  assert.equal(nomeDoApp({ classe: 'net.whatsapp.WhatsApp' }, c), 'WhatsApp');
});

test('no Mac também conta tudo com o modo ligado', () => {
  const c = mesclar(null, PADRAO_MAC);
  // o Mac manda o nome que o sistema mostra (localizedName); sem ele, sai do bundle id
  assert.equal(appAgora({ ...ligado('com.tinyspeck.slackmacgap'), janela: { classe: 'com.tinyspeck.slackmacgap', nome: 'Slack' } }, c), 'Slack');
  assert.equal(appAgora(ligado('com.tinyspeck.slackmacgap'), c), 'Slackmacgap');
  assert.equal(appAgora({ ...ligado('com.apple.Safari'), ativo: false }, c), null);
});

test('Mac e Linux têm as mesmas chaves e o mesmo bloqueio padrão', () => {
  assert.deepEqual(Object.keys(PADRAO_MAC).sort(), Object.keys(PADRAO).sort());
  assert.deepEqual(PADRAO_MAC.sites, PADRAO.sites);
  assert.equal(mesclar(null, PADRAO_MAC).minutosAteDesligar, 5);
  assert.deepEqual(mesclar({ sites: ['x.com'] }, PADRAO_MAC).apps, PADRAO_MAC.apps);
});

test('no Linux nada muda', () => {
  assert.deepEqual(mesclar(null), PADRAO);
});
