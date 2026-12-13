// Escuta o GNOME (janela em foco, parado/ativo, suspensão) e corta o tempo em trechos.
// Com o Modo Code ligado tudo conta; só para com o PC parado (sem mouse nem teclado) por minutosAteDesligar.
// Nada de timer: cada mudança chega por sinal. Tela travada desliga a extensão inteira (destroy grava o trecho).
import Gio from 'gi://Gio';
import { Contador, appAgora } from './nucleo/trechos.js';

export class Foco {
  // avisos = { quaseParado(), parado(), voltou() }: 1 min antes de desligar, na hora, e quando mexeu de novo
  constructor(config, aoFechar, avisos = {}) {
    this._config = config;
    this._aoFechar = aoFechar;
    this._avisos = avisos;
    this._contador = new Contador();
    this._segModo = 0;
    this._paradoMs = config.minutosAteDesligar * 60e3;
    this._monitor = global.backend.get_core_idle_monitor();
    this._sinais = { ligado: false, ativo: this._monitor.get_idletime() < this._paradoMs, travado: false, dormindo: false, janela: null };
    this._idVolta = 0;

    // 1 min antes: o ajudante só desliga 55 s depois de um pedido, então o pedido sai agora
    this._idQuase = this._monitor.add_idle_watch(this._paradoMs - 60e3, () => {
      this._esperarVolta();
      this._avisar('quaseParado');
    });
    // passou o tempo sem mexer: para de contar, recua o fim pro último movimento e desliga o modo
    this._idParado = this._monitor.add_idle_watch(this._paradoMs, () => {
      this._sinais.ativo = false;
      const agora = Date.now();
      this._recalcular(agora, agora - this._paradoMs);
      this._esperarVolta();
      this._avisar('parado');
    });
    if (!this._sinais.ativo) this._esperarVolta();

    this._idFoco = global.display.connect('notify::focus-window', () => this._trocouJanela());
    this._trocouJanela();

    this._idSono = Gio.DBus.system.signal_subscribe('org.freedesktop.login1', 'org.freedesktop.login1.Manager',
      'PrepareForSleep', '/org/freedesktop/login1', null, Gio.DBusSignalFlags.NONE,
      (_c, _s, _p, _i, _n, params) => {
        this._sinais.dormindo = params.deepUnpack()[0];
        this._recalcular(Date.now());
      });
    // desligar o PC não chama disable(): fecha e grava o trecho assim que o sistema avisa
    this._idDesligar = Gio.DBus.system.signal_subscribe('org.freedesktop.login1', 'org.freedesktop.login1.Manager',
      'PrepareForShutdown', '/org/freedesktop/login1', null, Gio.DBusSignalFlags.NONE,
      (_c, _s, _p, _i, _n, params) => {
        if (!params.deepUnpack()[0]) return;
        this._sinais.dormindo = true;
        this._recalcular(Date.now());
      });
  }

  // o aviso de "voltou" dispara uma vez só: precisa ser armado de novo a cada parada
  _esperarVolta() {
    if (this._idVolta) return;
    this._idVolta = this._monitor.add_user_active_watch(() => {
      this._idVolta = 0;
      this._sinais.ativo = true;
      this._recalcular(Date.now());
      this._avisar('voltou');
    });
  }

  _avisar(nome) {
    try {
      this._avisos[nome]?.();
    } catch (e) {
      console.error(`[zen] aviso ${nome}`, e);
    }
  }

  // hora do último movimento de mouse ou teclado (vai pro estado.json: serve pra saber, na volta da
  // tela travada ou de um reinício, se o PC ficou parado tempo demais)
  ultimoMovimento() {
    return Date.now() - this._monitor.get_idletime();
  }

  _trocouJanela() {
    const w = global.display.focus_window;
    this._sinais.janela = w ? { classe: w.get_wm_class() ?? '', titulo: '' } : null;
    this._recalcular(Date.now());
  }

  _recalcular(agora, fim = agora) {
    const fechado = this._contador.atualizar(appAgora(this._sinais, this._config), agora, fim);
    if (!fechado) return;
    this._segModo += fechado.seg;
    try {
      this._aoFechar(fechado);
    } catch (e) {
      console.error('[zen] não consegui gravar o trecho', e);
    }
  }

  // segBase = foco já contado neste modo antes de a extensão recarregar (login, tela destravada)
  ligar(segBase = 0) {
    this._segModo = segBase;
    this._sinais.ligado = true;
    this._recalcular(Date.now());
  }

  desligar() {
    this._sinais.ligado = false;
    this._recalcular(Date.now());
  }

  segundosDoModo() {
    return this._segModo + this._contador.segundosAbertos(Date.now());
  }

  trechoAberto() {
    const a = this._contador.aberto;
    return a ? { inicio: a.inicio, fim: Date.now(), app: a.app } : null;
  }

  destroy() {
    // tela travando sozinha depois de um tempo parado: o trecho termina no último movimento, não agora
    const agora = Date.now(), parado = this._monitor.get_idletime();
    this._sinais.ligado = false;
    this._recalcular(agora, parado >= this._paradoMs - 60e3 ? agora - parado : agora);
    this._monitor.remove_watch(this._idQuase);
    this._monitor.remove_watch(this._idParado);
    if (this._idVolta) this._monitor.remove_watch(this._idVolta);
    global.display.disconnect(this._idFoco);
    Gio.DBus.system.signal_unsubscribe(this._idSono);
    Gio.DBus.system.signal_unsubscribe(this._idDesligar);
  }
}
