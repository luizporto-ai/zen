// Zen: florzinha na barra; Modo Code tranca as distrações no PC inteiro e conta o foco real.
import GLib from 'gi://GLib';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';
import { mesclar } from './nucleo/config.js';
import { lerTrechos, somaEntre } from './nucleo/stats.js';
import { paraLinha, recuperar } from './nucleo/trechos.js';
import { lerJson, gravarJson, lerTexto, anexarLinha } from './dados.js';
import { trancar, pedirDesligar, destrancar, estaTrancado, protecao } from './bloqueio.js';
import { Foco } from './foco.js';
import { prepararIcones } from './zen.js';
import { Indicador } from './menu.js';

export default class Zen extends Extension {
  enable() {
    this._config = mesclar(lerJson('config.json', null));
    gravarJson('config.json', this._config); // deixa o arquivo à mão (e já migrado pra regra nova)

    // o hosts é a verdade: se o bloco está lá, o modo está ligado (reinício, tela destravada)
    const salvo = lerJson('estado.json', { ligado: false, inicio: 0 });
    const trancado = estaTrancado();
    this._estado = { ligado: trancado, inicio: trancado ? (salvo.ligado && salvo.inicio) || Date.now() : 0 };
    this._pedidoEm = 0;
    this._idSoltar = 0;
    // voltou da tela travada ou de um reinício: se o PC ficou parado mais que o limite, o modo acabou
    const limite = this._config.minutosAteDesligar * 60e3;
    const ficouFora = trancado && Number.isFinite(salvo.ultimoMovimento) && Date.now() - salvo.ultimoMovimento >= limite;
    if (ficouFora) this._estado = { ligado: false, inicio: 0 };

    // o PC desligou com um trecho aberto: o último retrato dele (de no máximo 1 min atrás) entra no histórico
    const perdido = recuperar(lerJson('aberto.json', null));
    if (perdido) anexarLinha('foco.jsonl', paraLinha(perdido));
    gravarJson('aberto.json', null);

    this._foco = new Foco(this._config, (t) => {
      anexarLinha('foco.jsonl', paraLinha(t));
      gravarJson('aberto.json', null);
    }, {
      quaseParado: () => this._prepararDesligar(),
      parado: () => this._desligarSozinho(),
      voltou: () => this._cancelarDesligar(),
    });
    if (this._estado.ligado) this._foco.ligar(somaEntre(this._trechosGravados(), this._estado.inicio, Date.now()));

    this._indicador = new Indicador({
      icones: prepararIcones(),
      ligado: () => this._estado.ligado,
      segundos: () => this._foco.segundosDoModo(),
      historico: () => this._historico(),
      sites: () => this._config.sites,
      ligar: async () => {
        this._pararSoltar();
        await trancar(this._config.sites);
        this._mudarEstado(true);
        this._foco.ligar(0);
      },
      pedirDesligar,
      desligar: async () => {
        await destrancar();
        this._foco.desligar();
        this._mudarEstado(false);
      },
      protecao,
      salvarSites: async (lista) => {
        this._config.sites = lista;
        gravarJson('config.json', this._config);
        if (this._estado.ligado) await trancar(lista);
      },
    });
    Main.panel.addToStatusArea(this.uuid, this._indicador);
    this._idMinuto = 0;
    this._ajustarMinuto();
    if (ficouFora) {
      gravarJson('estado.json', this._estado);
      this._indicador.avisar(this._textoDesligou());
      this._soltarSites();
    }
  }

  _textoDesligou() {
    return `Desliguei o Modo Code: o PC ficou ${this._config.minutosAteDesligar} min parado. Quando voltar, é só ligar de novo.`;
  }

  // 1 min antes do limite: pede ao ajudante agora pra poder soltar os sites na hora certa
  _prepararDesligar() {
    if (!this._estado.ligado) return;
    pedirDesligar()
      .then(() => { this._pedidoEm = Date.now(); })
      .catch((e) => console.error('[zen] pedido de desligar (parado)', e));
  }

  // mexeu antes do limite: o modo continua, e o pedido sai do hosts (on de novo grava o bloco sem ele)
  _cancelarDesligar() {
    if (!this._estado.ligado || !this._pedidoEm) return;
    this._pedidoEm = 0;
    trancar(this._config.sites).catch((e) => console.error('[zen] cancelar o desligar', e));
  }

  _desligarSozinho() {
    if (!this._estado.ligado) return;
    this._foco.desligar();
    this._mudarEstado(false);
    this._indicador?.avisar(this._textoDesligou());
    this._soltarSites();
  }

  // o modo já aparece desligado; os sites soltam quando o ajudante aceitar (55 s depois do pedido)
  async _soltarSites() {
    if (this._idSoltar) GLib.source_remove(this._idSoltar); // só o timer: o pedido de 1 min atrás vale
    this._idSoltar = 0;
    try {
      if (!this._pedidoEm || Date.now() - this._pedidoEm > 9 * 60e3) {
        await pedirDesligar();
        this._pedidoEm = Date.now();
      }
    } catch (e) {
      // ajudante antigo (sem pedir-off) aceita o off direto: segue e tenta assim mesmo
      console.error('[zen] pedido de desligar (soltar)', e);
      this._pedidoEm = Date.now() - 56e3;
    }
    const espera = Math.max(1, Math.ceil((this._pedidoEm + 56e3 - Date.now()) / 1000));
    this._idSoltar = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, espera, () => {
      this._idSoltar = 0;
      this._pedidoEm = 0;
      if (!this._estado.ligado) destrancar().catch((e) => console.error('[zen] soltar os sites', e));
      return GLib.SOURCE_REMOVE;
    });
  }

  _pararSoltar() {
    if (this._idSoltar) GLib.source_remove(this._idSoltar);
    this._idSoltar = 0;
    this._pedidoEm = 0;
  }

  _gravarEstado() {
    gravarJson('estado.json', { ...this._estado, ultimoMovimento: this._foco?.ultimoMovimento() ?? Date.now() });
  }

  _trechosGravados() {
    return lerTrechos(lerTexto('foco.jsonl'));
  }

  _historico() {
    const t = this._trechosGravados(), aberto = this._foco.trechoAberto();
    if (aberto) t.push(aberto);
    return t;
  }

  _mudarEstado(ligado) {
    this._estado = { ligado, inicio: ligado ? Date.now() : 0 };
    this._gravarEstado();
    this._ajustarMinuto();
  }

  // o único timer fixo, 1x por minuto e só com o modo ligado: número da barra + retrato do trecho aberto
  _ajustarMinuto() {
    if (this._estado.ligado && !this._idMinuto) {
      this._idMinuto = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 60, () => {
        this._indicador?.atualizarBarra();
        const aberto = this._foco?.trechoAberto();
        if (aberto) gravarJson('aberto.json', aberto);
        this._gravarEstado(); // se a luz cair, a volta sabe há quanto tempo o PC estava parado
        return GLib.SOURCE_CONTINUE;
      });
    } else if (!this._estado.ligado && this._idMinuto) {
      GLib.source_remove(this._idMinuto);
      this._idMinuto = 0;
    }
  }

  disable() {
    if (this._idMinuto) GLib.source_remove(this._idMinuto);
    this._idMinuto = 0;
    if (this._idSoltar) GLib.source_remove(this._idSoltar); // na volta, o enable confere de novo
    this._idSoltar = 0;
    this._gravarEstado(); // tela travando: grava o último movimento antes de sumir
    this._foco?.destroy(); // grava o trecho aberto
    this._foco = null;
    this._indicador?.destroy();
    this._indicador = null;
  }
}
