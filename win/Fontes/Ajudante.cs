// Ajudante do Zen no Windows: escreve ou apaga SÓ o bloco do Zen no hosts.
// Mesmo protocolo e mesmas regras do ajudante python do Linux e do Mac (ajudante/zen-hosts):
//   on <domínio>... | pedir-off | off | status | checar <domínio>...
// Desligar tem atrito aqui dentro: o "off" só vale entre 55 s e 10 min depois de um "pedir-off",
// e com o modo ligado o "on" só acrescenta. Domínio que mantém o sistema seguro nunca é bloqueado.
// C# 5 de propósito: compila com o csc.exe que já vem no Windows (.NET Framework 4.8).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Zen
{
    public class Recusa : Exception
    {
        public Recusa(string msg) : base(msg) { }
    }

    public class Protegido
    {
        public readonly string Motivo;
        public readonly string[] Dominios;
        public Protegido(string motivo, string[] dominios) { Motivo = motivo; Dominios = dominios; }
    }

    public class BlocoAtual
    {
        public List<string> Dominios = new List<string>();
        public long? Pedido;
    }

    public static class Hosts
    {
        public const string INICIO = "# >>> zen";
        public const string FIM = "# <<< zen";
        public const string PEDIDO = "# zen pedido ";
        public const int ESPERA = 55;      // a interface conta 60 s; a folga cobre o atraso da chamada
        public const int VALIDADE = 600;   // pedido esquecido não serve de passe livre depois
        public const int MAXIMO = 1000;
        // \A e \z: o $ do .NET aceitaria um \n no fim
        static readonly Regex HOST = new Regex(@"\A(?=.{1,253}\z)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z");
        static readonly Regex URL = new Regex(@"https?://([A-Za-z0-9.-]+)");

        // protegido = igual a um destes ou terminando em .um-destes. O primeiro que bater dá o motivo.
        public static readonly Protegido[] PROTEGIDOS = {
            new Protegido("atualização do Linux", new[] { "ubuntu.com", "canonical.com", "launchpad.net", "launchpadcontent.net", "snapcraft.io", "snapcraftcontent.com", "debian.org", "fedoraproject.org", "archlinux.org", "kernel.org", "gnome.org", "flathub.org", "fwupd.org", "linuxmint.com", "pop-os.org", "system76.com" }),
            new Protegido("atualização do Windows", new[] { "microsoft.com", "windows.com", "windowsupdate.com", "microsoftonline.com", "msftconnecttest.com", "msftncsi.com", "windows.net", "delivery.mp.microsoft.com" }),
            new Protegido("atualização da Apple", new[] { "apple.com", "cdn-apple.com", "apple-cloudkit.com", "mzstatic.com" }),
            new Protegido("atualização do navegador", new[] { "mozilla.org", "mozilla.net", "mozilla.com", "gvt1.com", "gvt2.com", "dl.google.com", "update.googleapis.com", "tools.google.com", "clients2.google.com", "edge.microsoft.com", "bravesoftware.com", "brave.com", "vivaldi.com", "opera.com" }),
            new Protegido("certificado de segurança (HTTPS)", new[] { "letsencrypt.org", "lencr.org", "digicert.com", "sectigo.com", "comodoca.com", "usertrust.com", "globalsign.com", "globalsign.net", "entrust.net", "identrust.com", "godaddy.com", "pki.goog", "gstatic.com", "googleapis.com", "amazontrust.com", "ssl.com", "certum.pl" }),
            new Protegido("relógio do sistema", new[] { "ntp.org", "time.google.com", "time.cloudflare.com", "nist.gov" }),
            new Protegido("antivírus", new[] { "clamav.net", "avast.com", "avg.com", "avira.com", "kaspersky.com", "kaspersky-labs.com", "eset.com", "bitdefender.com", "bitdefender.net", "malwarebytes.com", "norton.com", "nortonlifelock.com", "mcafee.com", "sophos.com", "trendmicro.com", "crowdstrike.com", "sentinelone.net", "f-secure.com", "withsecure.com", "emsisoft.com", "virustotal.com" }),
        };

        public static bool Valido(string d) { return HOST.IsMatch(d); }

        static string[] Linhas(string texto)
        {
            var l = texto.Replace("\r\n", "\n").Split('\n').ToList();
            if (l.Count > 0 && l[l.Count - 1] == "") l.RemoveAt(l.Count - 1);  // como o splitlines do python
            return l.ToArray();
        }

        public static string SemBloco(string texto)
        {
            var saida = new List<string>();
            bool dentro = false;
            foreach (var linha in Linhas(texto))
            {
                var s = linha.Trim();
                if (s == INICIO) { dentro = true; continue; }
                if (dentro)
                {
                    if (s == FIM) { dentro = false; continue; }
                    if (s == "" || s.StartsWith("0.0.0.0 ") || s.StartsWith(":: ") || s.StartsWith(PEDIDO)) continue;
                    dentro = false;  // bloco sem fim: o que vem depois não é nosso
                }
                saida.Add(linha);
            }
            while (saida.Count > 0 && saida[saida.Count - 1].Trim() == "") saida.RemoveAt(saida.Count - 1);
            return string.Join("\n", saida) + "\n";
        }

        public static string ComBloco(string texto, IList<string> dominios, long? pedido)
        {
            var linhas = new List<string> { INICIO };
            if (pedido.HasValue) linhas.Add(PEDIDO + pedido.Value);
            foreach (var d in dominios) { linhas.Add("0.0.0.0 " + d); linhas.Add(":: " + d); }
            linhas.Add(FIM);
            return SemBloco(texto) + "\n" + string.Join("\n", linhas) + "\n";
        }

        // domínios e pedido do bloco atual, ou null se não há bloco inteiro
        public static BlocoAtual Bloco(string texto)
        {
            var b = new BlocoAtual();
            bool dentro = false;
            foreach (var linha in Linhas(texto))
            {
                var s = linha.Trim();
                if (s == INICIO) { dentro = true; continue; }
                if (!dentro) continue;
                if (s == FIM) return b;
                if (s.StartsWith(PEDIDO))
                {
                    long p;
                    b.Pedido = long.TryParse(s.Substring(PEDIDO.Length), out p) ? p : (long?)null;
                }
                else if (s.StartsWith("0.0.0.0 ")) b.Dominios.Add(s.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries)[1]);
                else if (s != "" && !s.StartsWith(":: ")) break;
            }
            return null;  // sem bloco, ou bloco quebrado: não conta como Modo Code ligado
        }

        public static string Protecao(string d, ICollection<string> fontes)
        {
            foreach (var p in PROTEGIDOS)
                foreach (var x in p.Dominios)
                    if (d == x || d.EndsWith("." + x)) return p.Motivo;
            foreach (var x in fontes)
                if (d == x || d.EndsWith("." + x)) return "repositório de atualização deste PC";
            return null;
        }

        public static HashSet<string> FontesDe(string pasta)
        {
            var hosts = new HashSet<string>();
            if (string.IsNullOrEmpty(pasta) || !Directory.Exists(pasta)) return hosts;
            foreach (var a in Directory.GetFiles(pasta, "*", SearchOption.AllDirectories))
            {
                try { foreach (Match m in URL.Matches(File.ReadAllText(a))) hosts.Add(m.Groups[1].Value.ToLowerInvariant()); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
            return hosts;
        }
    }

    // Lê, decide e grava. Usado pela linha de comando e pelo serviço.
    public class Ajudante
    {
        public readonly string Caminho;
        readonly Func<long> agora;
        readonly HashSet<string> fontes;
        public readonly bool Real;

        public static readonly string HOSTS_REAL = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"drivers\etc\hosts");

        public Ajudante(string caminho, Func<long> agora, HashSet<string> fontes)
        {
            Caminho = caminho;
            this.agora = agora;
            this.fontes = fontes;
            Real = string.Equals(Path.GetFullPath(caminho), Path.GetFullPath(HOSTS_REAL), StringComparison.OrdinalIgnoreCase);
        }

        public static long Epoch() { return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; }

        // variáveis de teste só valem fora de uma conta de sistema (o serviço roda como SYSTEM)
        public static Ajudante DoAmbiente()
        {
            bool sistema = WindowsIdentity.GetCurrent().IsSystem;
            string h = sistema ? null : Environment.GetEnvironmentVariable("ZEN_HOSTS");
            string a = sistema ? null : Environment.GetEnvironmentVariable("ZEN_AGORA");
            string f = sistema ? null : Environment.GetEnvironmentVariable("ZEN_FONTES");
            Func<long> relogio = Epoch;
            if (!string.IsNullOrEmpty(a)) { long v = long.Parse(a); relogio = () => v; }
            return new Ajudante(string.IsNullOrEmpty(h) ? HOSTS_REAL : h, relogio, Hosts.FontesDe(f));
        }

        string Ler() { return File.ReadAllText(Caminho, Encoding.UTF8); }

        void Gravar(string texto, string original)
        {
            if (original.Contains("\r\n")) texto = texto.Replace("\n", "\r\n");  // o hosts do Windows é CRLF
            var pasta = Path.GetDirectoryName(Path.GetFullPath(Caminho));
            var tmp = Path.Combine(pasta, ".hosts-zen-" + Guid.NewGuid().ToString("N"));
            var attrs = File.GetAttributes(Caminho);
            try
            {
                File.WriteAllText(tmp, texto, new UTF8Encoding(false));
                if ((attrs & FileAttributes.ReadOnly) != 0) File.SetAttributes(Caminho, attrs & ~FileAttributes.ReadOnly);
                File.Replace(tmp, Caminho, null);   // atômico, e o hosts fica com as permissões que tinha
                if ((attrs & FileAttributes.ReadOnly) != 0) File.SetAttributes(Caminho, attrs);
            }
            finally
            {
                if (File.Exists(tmp)) File.Delete(tmp);
            }
            if (Real) DnsFlushResolverCache();  // sem isso o site trancado segue abrindo pelo cache
        }

        [DllImport("dnsapi.dll")]
        static extern bool DnsFlushResolverCache();

        // devolve o que vai pra saída padrão; avisos vão pra lista
        public string Executar(string[] args, List<string> avisos)
        {
            if (args.Length == 0) throw new Recusa("uso: zen-hosts on <domínio>... | pedir-off | off | status | checar <domínio>...");
            var cmd = args[0];
            var resto = args.Skip(1).ToArray();
            if (cmd == "status")
                return Linhas0(Ler()).Any(l => l.Trim() == Hosts.INICIO) ? "on" : "off";
            if (cmd == "pedir-off")
            {
                var texto = Ler();
                var atual = Hosts.Bloco(texto);
                if (atual == null) throw new Recusa("o Modo Code não está ligado");
                Gravar(Hosts.ComBloco(texto, atual.Dominios, agora()), texto);
                return "ok";
            }
            if (cmd == "off")
            {
                var texto = Ler();
                var atual = Hosts.Bloco(texto);
                if (atual != null)
                {
                    if (!atual.Pedido.HasValue) throw new Recusa("peça antes com pedir-off (o Zen espera 60 s)");
                    long passou = agora() - atual.Pedido.Value;
                    if (passou < Hosts.ESPERA) throw new Recusa("espere " + (Hosts.ESPERA - passou) + "s");
                    if (passou > Hosts.VALIDADE) throw new Recusa("o pedido venceu, peça de novo com pedir-off");
                }
                Gravar(Hosts.SemBloco(texto), texto);
                return "ok";
            }
            if (cmd == "on" || cmd == "checar")
            {
                var dominios = new List<string>();
                foreach (var bruto in resto)
                {
                    var d = bruto.ToLowerInvariant();
                    if (!Hosts.Valido(d)) throw new Recusa("domínio inválido: '" + d + "'");
                    if (!dominios.Contains(d)) dominios.Add(d);
                }
                if (dominios.Count == 0 || dominios.Count > Hosts.MAXIMO) throw new Recusa("passe de 1 a 1000 domínios");
                if (cmd == "checar")
                {
                    var saida = new List<string>();
                    foreach (var d in dominios)
                    {
                        var motivo = Hosts.Protecao(d, fontes);
                        saida.Add(motivo != null ? "protegido " + d + " " + motivo : "livre " + d);
                    }
                    return string.Join("\n", saida);
                }
                var livres = new List<string>();
                foreach (var d in dominios)
                {
                    var motivo = Hosts.Protecao(d, fontes);
                    if (motivo != null) avisos.Add("ignorado " + d + ": " + motivo);
                    else livres.Add(d);
                }
                if (livres.Count == 0) throw new Recusa("nenhum domínio pode ser bloqueado: todos mantêm o sistema seguro");
                var texto = Ler();
                var atual = Hosts.Bloco(texto);
                if (atual != null)
                {
                    // ligado: encolher a lista solta site, então só com pedido válido. Sem pedido, só acrescenta.
                    long? p = atual.Pedido;
                    bool valido = p.HasValue && agora() - p.Value >= Hosts.ESPERA && agora() - p.Value <= Hosts.VALIDADE;
                    if (!valido) foreach (var d in atual.Dominios) if (!livres.Contains(d)) livres.Add(d);
                }
                Gravar(Hosts.ComBloco(texto, livres.Take(Hosts.MAXIMO).ToList(), null), texto);
                return "ok";
            }
            throw new Recusa("comando desconhecido: '" + cmd + "'");
        }

        // o serviço regrava o bloco quando alguém (Defender, edição na mão) apaga o hosts com o modo ligado
        public bool Ligado(out List<string> dominios)
        {
            var b = Hosts.Bloco(Ler());
            dominios = b == null ? null : b.Dominios;
            return b != null;
        }

        public void Reaplicar(IList<string> dominios)
        {
            var texto = Ler();
            Gravar(Hosts.ComBloco(texto, dominios, null), texto);
        }

        static IEnumerable<string> Linhas0(string t) { return t.Replace("\r\n", "\n").Split('\n'); }

        // um de cada vez, venha da linha de comando ou do serviço
        public static readonly string TRAVA = @"Global\zen-hosts";
    }

    public static class LinhaDeComando
    {
        public static int Main(string[] args)
        {
            Console.OutputEncoding = new UTF8Encoding(false);
            using (var trava = new Mutex(false, Ajudante.TRAVA))
            {
                try { trava.WaitOne(); } catch (AbandonedMutexException) { }
                try
                {
                    var avisos = new List<string>();
                    var saida = Ajudante.DoAmbiente().Executar(args, avisos);
                    foreach (var a in avisos) Console.Error.WriteLine(a);
                    Console.WriteLine(saida);
                    return 0;
                }
                catch (Recusa e)
                {
                    Console.Error.WriteLine(e.Message);
                    return 2;
                }
                finally { trava.ReleaseMutex(); }
            }
        }
    }
}
