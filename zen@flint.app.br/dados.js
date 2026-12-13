// Arquivos do Zen em ~/.local/share/zen (config, estado e histórico de foco).
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';

export const PASTA = GLib.build_filenamev([GLib.get_user_data_dir(), 'zen']);
const arquivo = (nome) => Gio.File.new_for_path(GLib.build_filenamev([PASTA, nome]));
const garantirPasta = () => GLib.mkdir_with_parents(PASTA, 0o700);

export function lerCaminho(caminho) {
  try {
    const [, bytes] = Gio.File.new_for_path(caminho).load_contents(null);
    return new TextDecoder().decode(bytes);
  } catch {
    return '';
  }
}

export const lerTexto = (nome) => lerCaminho(GLib.build_filenamev([PASTA, nome]));

export function lerJson(nome, padrao) {
  try {
    return JSON.parse(lerTexto(nome));
  } catch {
    return padrao;
  }
}

export function gravarJson(nome, obj) {
  garantirPasta();
  arquivo(nome).replace_contents(new TextEncoder().encode(JSON.stringify(obj, null, 2) + '\n'),
    null, false, Gio.FileCreateFlags.REPLACE_DESTINATION, null);
}

export function anexarLinha(nome, linha) {
  garantirPasta();
  const s = arquivo(nome).append_to(Gio.FileCreateFlags.NONE, null);
  s.write_all(new TextEncoder().encode(linha + '\n'), null);
  s.close(null);
}
