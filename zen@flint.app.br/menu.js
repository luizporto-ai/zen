// O menu do Zen: o Zen falando, o botão Modo Code, o atrito pra desligar e as abas Foco / Stats / Bloqueios.
import St from 'gi://St';
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import { resumo, diasSeguidos, duracao } from './nucleo/stats.js';
import { normalizar } from './nucleo/hosts.js';

const ESPERA_SEG = 60;
const SUB = { foco: 'protegendo seu foco', duvida: 'desconfiado', triste: 'esperando você pensar', dorme: 'dormindo' };
const relogio = (s) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;

export const Indicador = GObject.registerClass(
class Indicador extends PanelMenu.Button {
  // app = { icones, ligado(), segundos(), historico(), sites(), ligar(), pedirDesligar(), desligar(), salvarSites(lista), protecao(dominio) }
  _init(app) {
    super._init(0.5, 'Zen');
    this._app = app;
    this._icones = app.icones;
    this._view = 'principal';
    this._aba = 'foco';
    this._periodo = 'semana';
    this._aviso = null;
    this._idPisca = 0;
    this._idPiscaVolta = 0;
    this._idEspera = 0;

    const barra = new St.BoxLayout({ style_class: 'vf-barra' });
    this._iconeBarra = new St.Icon({ icon_size: 16, y_align: Clutter.ActorAlign.CENTER });
    this._rotuloBarra = new St.Label({ style_class: 'vf-barra-tempo', y_align: Clutter.ActorAlign.CENTER });
    barra.add_child(this._iconeBarra);
    barra.add_child(this._rotuloBarra);
    this.add_child(barra);

    this.menu.actor.add_style_class_name('vf-popup');
    const item = new PopupMenu.PopupBaseMenuItem({ reactive: false, can_focus: false });
    item.add_style_class_name('vf-item');
    this._corpo = new St.BoxLayout({ vertical: true, style_class: 'vf-corpo', x_expand: true });
    item.add_child(this._corpo);
    this.menu.addMenuItem(item);

    this.menu.connect('open-state-changed', (_m, aberto) => {
      if (aberto) {
        this._view = 'principal';
        this._render();
        this._comecarPisca();
      } else {
        this._pararPisca();
        this._pararEspera();
      }
    });
    this.atualizarBarra();
  }

  atualizarBarra() {
    const ligado = this._app.ligado();
    this._iconeBarra.gicon = this._icones[ligado ? 'foco' : 'dorme'];
    this._rotuloBarra.text = ligado ? duracao(this._app.segundos()) : '';
    this._rotuloBarra.visible = ligado;
  }

  // aviso que vem de fora (desligou sozinho com o PC parado): o Zen fala na próxima vez que o menu abrir
  avisar(texto) {
    this._aviso = texto;
    this._pararEspera();
    this._view = 'principal';
    this._depoisDeMudar();
  }

  _render() {
    this._corpo.destroy_all_children();
    const ligado = this._app.ligado();
    const cara = { pergunta: 'duvida', certeza: 'triste' }[this._view] ?? (ligado ? 'foco' : 'dorme');
    this._corpo.add_child(this._cabeca(cara));
    this._corpo.add_child(this._fala(this._textoFala(ligado)));
    if (this._view === 'pergunta') {
      this._corpo.add_child(this._dois(
        this._bt('Vai sim', 'vf-fantasma', () => this._irPara('certeza')),
        this._bt('Volto pro foco', 'vf-cheio', () => this._irPara('principal'))));
    } else if (this._view === 'certeza') {
      this._corpo.add_child(this._certeza());
    } else {
      this._corpo.add_child(this._botao(ligado));
      this._corpo.add_child(this._segmentado([['foco', 'Foco'], ['stats', 'Stats'], ['bloqueios', 'Bloqueios']], this._aba,
        (id) => { this._aba = id; this._render(); }));
      this._corpo.add_child(this._conteudoAba(ligado));
    }
  }

  _cabeca(cara) {
    const box = new St.BoxLayout({ style_class: 'vf-cabeca' });
    this._iconeZen = new St.Icon({ gicon: this._icones[cara], icon_size: 58 });
    this._caraAtual = cara;
    const txt = new St.BoxLayout({ vertical: true, y_align: Clutter.ActorAlign.CENTER });
    txt.add_child(new St.Label({ text: 'Zen', style_class: 'vf-nome' }));
    txt.add_child(new St.Label({ text: SUB[cara], style_class: 'vf-sub' }));
    box.add_child(this._iconeZen);
    box.add_child(txt);
    return box;
  }

  _fala(texto) {
    const l = new St.Label({ text: texto, style_class: 'vf-fala' });
    l.clutter_text.line_wrap = true;
    l.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
    return l;
  }

  _textoFala(ligado) {
    if (this._view === 'pergunta') return 'Desligar agora vai te ajudar? Ou é a vontade de abrir o Instagram falando?';
    if (this._view === 'certeza') return `Tem certeza? Respira ${ESPERA_SEG} segundos comigo. Se ainda quiser depois, eu libero.`;
    if (this._aviso) {
      const a = this._aviso;
      this._aviso = null;
      return a;
    }
    if (!ligado) return 'Bora focar? Liga o Modo Code e eu tranco as distrações.';
    return `${duracao(this._app.segundos())} de foco real. Instagram, TikTok e YouTube estão trancados. Segue o jogo.`;
  }

  _bt(texto, classe, fn) {
    const b = new St.Button({ label: texto, style_class: `vf-bt ${classe}`, x_expand: true, can_focus: true });
    b.connect('clicked', fn);
    return b;
  }

  _dois(a, b) {
    const box = new St.BoxLayout({ style_class: 'vf-dois' });
    box.add_child(a);
    box.add_child(b);
    return box;
  }

  _botao(ligado) {
    const b = new St.Button({ style_class: `vf-botao ${ligado ? 'vf-on' : 'vf-off'}`, x_expand: true, can_focus: true });
    const box = new St.BoxLayout({ x_expand: true });
    box.add_child(new St.Label({ text: 'Modo Code', x_expand: true, y_align: Clutter.ActorAlign.CENTER }));
    const sw = new St.BoxLayout({ style_class: 'vf-sw', y_align: Clutter.ActorAlign.CENTER });
    sw.add_child(new St.Widget({ style_class: 'vf-sw-bola', x_expand: true, x_align: ligado ? Clutter.ActorAlign.END : Clutter.ActorAlign.START }));
    box.add_child(sw);
    b.set_child(box);
    b.connect('clicked', () => (ligado ? this._irPara('pergunta') : this._ligar()));
    return b;
  }

  _certeza() {
    this._pararEspera();
    let restante = ESPERA_SEG;
    // o relógio que vale é o do ajudante: sem esse pedido, o off de daqui a 60 s é recusado
    this._app.pedirDesligar().catch((e) => console.error('[zen] pedido de desligar', e));
    const desligar = this._bt(`Desligar em ${relogio(restante)}`, 'vf-fantasma vf-apagado', () => {
      if (restante <= 0) this._desligar();
    });
    this._idEspera = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
      restante--;
      if (restante > 0) {
        desligar.label = `Desligar em ${relogio(restante)}`;
        return GLib.SOURCE_CONTINUE;
      }
      desligar.label = 'Desligar';
      desligar.remove_style_class_name('vf-apagado');
      this._idEspera = 0;
      return GLib.SOURCE_REMOVE;
    });
    return this._dois(desligar, this._bt('Desisti, volto', 'vf-cheio', () => this._irPara('principal')));
  }

  _irPara(view) {
    this._pararEspera();
    this._view = view;
    this._render();
  }

  async _ligar() {
    try {
      await this._app.ligar();
      this._aviso = 'Trancado. Recarrega as abas que já estavam abertas, aí o bloqueio pega nelas também.';
    } catch (e) {
      console.error('[zen] não consegui trancar', e);
      this._aviso = 'Não consegui trancar. Roda o instalar.sh de novo.';
    }
    this._depoisDeMudar();
  }

  async _desligar() {
    try {
      await this._app.desligar();
      this._aviso = 'Destrancado. Quando quiser voltar, tô aqui.';
    } catch (e) {
      console.error('[zen] não consegui destrancar', e);
      this._aviso = /espere/.test(e.message)
        ? 'Quase: espera mais uns segundos e tenta de novo.'
        : 'Não consegui destrancar. Roda o instalar.sh de novo.';
    }
    this._view = 'principal';
    this._depoisDeMudar();
  }

  _depoisDeMudar() {
    this.atualizarBarra();
    if (this.menu.isOpen) this._render();
  }

  _segmentado(opcoes, atual, fn) {
    const box = new St.BoxLayout({ style_class: 'vf-abas' });
    for (const [id, nome] of opcoes) {
      const b = new St.Button({ label: nome, style_class: `vf-aba${id === atual ? ' vf-aba-ativa' : ''}`, x_expand: true });
      b.connect('clicked', () => fn(id));
      box.add_child(b);
    }
    return box;
  }

  _conteudoAba(ligado) {
    if (this._aba === 'stats') return this._stats();
    if (this._aba === 'bloqueios') return this._bloqueios(ligado);
    const t = this._app.historico(), agora = Date.now();
    return this._cartoes([[duracao(resumo(t, 'dia', agora).total), 'foco real hoje'], [String(diasSeguidos(t, agora)), 'dias seguidos com foco']]);
  }

  _cartoes(pares) {
    const box = new St.BoxLayout({ style_class: 'vf-cartoes' });
    for (const [numero, rotulo] of pares) {
      const c = new St.BoxLayout({ vertical: true, style_class: 'vf-cartao', x_expand: true });
      c.add_child(new St.Label({ text: numero, style_class: 'vf-numero' }));
      c.add_child(new St.Label({ text: rotulo, style_class: 'vf-rotulo' }));
      box.add_child(c);
    }
    return box;
  }

  _stats() {
    const box = new St.BoxLayout({ vertical: true, style_class: 'vf-stats' });
    box.add_child(this._segmentado([['dia', 'Hoje'], ['semana', 'Semana'], ['mes', 'Mês']], this._periodo,
      (id) => { this._periodo = id; this._render(); }));
    const r = resumo(this._app.historico(), this._periodo, Date.now());
    const nome = { dia: 'hoje', semana: 'na semana', mes: 'no mês' }[this._periodo];
    const contra = { dia: 'vs ontem até agora', semana: 'vs semana passada', mes: 'vs mês passado' }[this._periodo];
    const variacao = r.variacao === null ? 'novo' : `${r.variacao > 0 ? '+' : ''}${r.variacao}%`;
    box.add_child(this._cartoes([[duracao(r.total), `foco real ${nome}`], [variacao, contra]]));
    box.add_child(this._barras(r.barras));
    const apps = new St.BoxLayout({ vertical: true, style_class: 'vf-apps' });
    for (const a of r.apps.slice(0, 5)) {
      const linha = new St.BoxLayout({ style_class: 'vf-app-linha' });
      linha.add_child(new St.Label({ text: a.app, x_expand: true, style_class: 'vf-app' }));
      linha.add_child(new St.Label({ text: duracao(a.seg), style_class: 'vf-app-tempo' }));
      apps.add_child(linha);
    }
    if (!r.apps.length) apps.add_child(new St.Label({ text: 'Nada contado ainda nesse período.', style_class: 'vf-rotulo' }));
    box.add_child(apps);
    return box;
  }

  _barras(barras) {
    const ALTURA = 72, max = Math.max(1, ...barras.map((b) => b.seg));
    const maior = barras.findIndex((b) => b.seg > 0 && b.seg === max);
    const box = new St.BoxLayout({ style_class: 'vf-barras' });
    barras.forEach((b, i) => {
      const col = new St.BoxLayout({ vertical: true, x_expand: true, y_expand: true, y_align: Clutter.ActorAlign.END });
      col.add_child(new St.Widget({ style_class: `vf-barra-col${i === maior ? ' vf-barra-alta' : ''}`, height: Math.max(4, Math.round((b.seg / max) * ALTURA)), x_expand: true }));
      const rotulo = barras.length <= 7 || i % 6 === 0 ? b.rotulo : ' ';
      col.add_child(new St.Label({ text: rotulo, style_class: 'vf-barra-rotulo', x_align: Clutter.ActorAlign.CENTER }));
      box.add_child(col);
    });
    return box;
  }

  _bloqueios(ligado) {
    const box = new St.BoxLayout({ vertical: true, style_class: 'vf-bloqueios' });
    const lista = new St.BoxLayout({ vertical: true });
    for (const site of this._app.sites()) {
      const linha = new St.BoxLayout({ style_class: 'vf-site' });
      linha.add_child(new St.Label({ text: site, x_expand: true, y_align: Clutter.ActorAlign.CENTER }));
      // com o modo ligado não dá pra tirar site: seria um jeito de pular o atrito
      if (!ligado) {
        const x = new St.Button({ label: '×', style_class: 'vf-site-x' });
        x.connect('clicked', () => this._salvarSites(this._app.sites().filter((s) => s !== site)));
        linha.add_child(x);
      }
      lista.add_child(linha);
    }
    const scroll = new St.ScrollView({ style_class: 'vf-lista', hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.AUTOMATIC });
    scroll.set_child(lista);
    box.add_child(scroll);

    const entrada = new St.Entry({ hint_text: 'adicionar site (ex.: x.com)', style_class: 'vf-entrada', can_focus: true, x_expand: true });
    entrada.clutter_text.connect('activate', async () => {
      const d = normalizar(entrada.get_text());
      if (!d) {
        this._aviso = 'Esse endereço não parece um site. Tenta algo tipo x.com.';
        this._render();
        return;
      }
      let motivo = null;
      try {
        motivo = await this._app.protecao(d);
      } catch (e) {
        console.error('[zen] não consegui checar o domínio', e); // o ajudante filtra de novo no "on"
      }
      if (motivo) {
        this._aviso = `Não dá pra bloquear ${d}: é ${motivo}. Bloquear isso deixaria o PC inseguro.`;
        this._render();
        return;
      }
      if (!this._app.sites().includes(d)) this._salvarSites([...this._app.sites(), d]);
      else entrada.set_text('');
    });
    box.add_child(entrada);
    if (ligado) box.add_child(new St.Label({ text: 'Pra tirar um site, desliga o Modo Code antes.', style_class: 'vf-dica' }));
    return box;
  }

  async _salvarSites(lista) {
    try {
      await this._app.salvarSites(lista);
    } catch (e) {
      console.error('[zen] não consegui reaplicar o bloqueio', e);
      this._aviso = 'Salvei a lista, mas não consegui reaplicar o bloqueio agora.';
    }
    if (this.menu.isOpen) this._render();
  }

  // piscada só com o menu aberto: menu fechado não anima nada
  _comecarPisca() {
    this._pararPisca();
    this._idPisca = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 5, () => {
      const zen = this._iconeZen, cara = this._caraAtual;
      if (!zen || cara === 'dorme' || this._idPiscaVolta) return GLib.SOURCE_CONTINUE;
      zen.gicon = this._icones.pisca;
      this._idPiscaVolta = GLib.timeout_add(GLib.PRIORITY_LOW, 160, () => {
        this._idPiscaVolta = 0;
        if (this._iconeZen === zen) zen.gicon = this._icones[cara];
        return GLib.SOURCE_REMOVE;
      });
      return GLib.SOURCE_CONTINUE;
    });
  }

  _pararPisca() {
    if (this._idPisca) GLib.source_remove(this._idPisca);
    if (this._idPiscaVolta) GLib.source_remove(this._idPiscaVolta);
    this._idPisca = 0;
    this._idPiscaVolta = 0;
  }

  _pararEspera() {
    if (this._idEspera) GLib.source_remove(this._idEspera);
    this._idEspera = 0;
  }

  destroy() {
    this._pararPisca();
    this._pararEspera();
    super.destroy();
  }
});
