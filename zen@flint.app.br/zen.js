// Grava as caras do Zen como SVG no cache e devolve um ícone pra cada uma.
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import { zenSvg, CARAS } from './nucleo/zen-svg.js';

const PASTA = GLib.build_filenamev([GLib.get_user_cache_dir(), 'zen']);

export function prepararIcones() {
  GLib.mkdir_with_parents(PASTA, 0o700);
  const icones = {};
  for (const cara of Object.keys(CARAS)) {
    const f = Gio.File.new_for_path(GLib.build_filenamev([PASTA, `zen-${cara}.svg`]));
    f.replace_contents(new TextEncoder().encode(zenSvg(cara)), null, false, Gio.FileCreateFlags.REPLACE_DESTINATION, null);
    icones[cara] = new Gio.FileIcon({ file: f });
  }
  return icones;
}
