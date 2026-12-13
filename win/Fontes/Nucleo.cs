// O núcleo do Zen no Windows: a mesma conta do nucleo/ em JS (config, hosts, stats, trechos), portada pra C# 5.
// Os vetores de testes/vetores.json saem do JS (scripts/vetores.mjs) e o autoteste confere que aqui dá igual.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Zen
{
    public class AppConhecido
    {
        public string classe;
        public string nome;
        public AppConhecido() { }
        public AppConhecido(string classe, string nome) { this.classe = classe; this.nome = nome; }
    }

    public class Config
    {
        public List<string> sites = new List<string>();
        public List<AppConhecido> apps = new List<AppConhecido>();
        public List<string> navegadores = new List<string>();
        public int minutosAteDesligar = 5;

        // No Windows a "classe" é o nome do executável em foco, sem o .exe (Code, idea64, WindowsTerminal...)
        public static Config Padrao()
        {
            var c = new Config();
            c.sites.AddRange(new[] {
                "instagram.com", "i.instagram.com", "l.instagram.com",
                "tiktok.com", "m.tiktok.com", "vm.tiktok.com",
                "youtube.com", "m.youtube.com", "youtu.be", "youtube-nocookie.com" });
            c.apps.AddRange(new[] {
                new AppConhecido("code", "VS Code"), new AppConhecido("cursor", "Cursor"),
                new AppConhecido("idea64", "IntelliJ"), new AppConhecido("pycharm64", "PyCharm"),
                new AppConhecido("rider64", "Rider"), new AppConhecido("devenv", "Visual Studio"),
                new AppConhecido("zed", "Zed"), new AppConhecido("sublime_text", "Sublime Text"),
                new AppConhecido("windowsterminal", "Terminal"), new AppConhecido("powershell", "PowerShell"),
                new AppConhecido("pwsh", "PowerShell"), new AppConhecido("cmd", "Prompt de Comando") });
            c.navegadores.AddRange(new[] { "chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "arc" });
            return c;
        }

        // mesma regra do mesclar() do JS: o que vier quebrado volta pro padrão
        public static Config Mesclar(object salvo)
        {
            var b = Padrao();
            var s = salvo as IDictionary<string, object>;
            if (s == null) return b;
            var c = new Config();
            c.sites = ListaTexto(s, "sites") ?? b.sites;
            object appsBruto;
            var apps = s.TryGetValue("apps", out appsBruto) ? appsBruto as IEnumerable : null;
            if (apps != null && !(apps is string))
            {
                foreach (var a in apps)
                {
                    var d = a as IDictionary<string, object>;
                    if (d == null) continue;
                    var classe = Texto(d, "classe"); var nome = Texto(d, "nome");
                    if (!string.IsNullOrEmpty(classe) && !string.IsNullOrEmpty(nome)) c.apps.Add(new AppConhecido(classe, nome));
                }
            }
            else c.apps = b.apps;
            c.navegadores = ListaTexto(s, "navegadores") ?? b.navegadores;
            object m;
            double v;
            c.minutosAteDesligar = s.TryGetValue("minutosAteDesligar", out m) && m != null &&
                double.TryParse(Convert.ToString(m, CultureInfo.InvariantCulture), NumberStyles.Float, CultureInfo.InvariantCulture, out v) && v >= 2
                ? (int)v : b.minutosAteDesligar;
            return c;
        }

        static string Texto(IDictionary<string, object> d, string k)
        {
            object v;
            return d.TryGetValue(k, out v) && v != null ? Convert.ToString(v, CultureInfo.InvariantCulture) : null;
        }

        static List<string> ListaTexto(IDictionary<string, object> d, string k)
        {
            object v;
            if (!d.TryGetValue(k, out v)) return null;
            var e = v as IEnumerable;
            if (e == null || v is string) return null;
            var l = new List<string>();
            foreach (var x in e) l.Add(Convert.ToString(x, CultureInfo.InvariantCulture));
            return l;
        }

        public Dictionary<string, object> ParaJson()
        {
            return new Dictionary<string, object> {
                { "sites", sites },
                { "apps", apps.Select(a => new Dictionary<string, object> { { "classe", a.classe }, { "nome", a.nome } }).ToList() },
                { "navegadores", navegadores },
                { "minutosAteDesligar", minutosAteDesligar },
            };
        }
    }

    // nucleo/hosts.js: normaliza o que o usuário digita e expande a lista pro bloco do hosts
    public static class Sites
    {
        static readonly Regex HOST = new Regex(@"\A(?=.{1,253}\z)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z");
        static readonly string[] SEGUNDO_NIVEL = { "com", "net", "org", "gov", "edu" };

        public static string Normalizar(string entrada)
        {
            var d = (entrada ?? "").Trim().ToLowerInvariant();
            d = Regex.Replace(d, @"^[a-z]+://", "");
            d = Regex.Replace(d, @"[/?#].*$", "", RegexOptions.Singleline);
            d = Regex.Replace(d, @":\d+$", "");
            d = Regex.Replace(d, @"\.$", "");
            return HOST.IsMatch(d) ? d : null;
        }

        static bool EhRaiz(string d)
        {
            var p = d.Split('.');
            return p.Length == 2 || (p.Length == 3 && SEGUNDO_NIVEL.Contains(p[1]) && p[2].Length == 2);
        }

        public static List<string> Expandir(IEnumerable<string> sites)
        {
            var saida = new List<string>();
            foreach (var s in sites)
            {
                var d = Normalizar(s);
                if (d == null) continue;
                foreach (var x in EhRaiz(d) ? new[] { d, "www." + d } : new[] { d })
                    if (!saida.Contains(x)) saida.Add(x);
            }
            return saida;
        }
    }

    public class Trecho
    {
        public long inicio, fim;
        public string app;
        public long seg;
    }

    public class Barra { public string rotulo; public long seg; }
    public class TempoApp { public string app; public long seg; }

    public class Resumo
    {
        public long total, anterior;
        public long? variacao;
        public List<Barra> barras = new List<Barra>();
        public List<TempoApp> apps = new List<TempoApp>();
    }

    // nucleo/stats.js
    public static class Stats
    {
        static readonly string[] DIAS = { "seg", "ter", "qua", "qui", "sex", "sáb", "dom" };

        // Math.round do JS (meio sobe, inclusive nos negativos)
        public static long Arred(double x) { return (long)Math.Floor(x + 0.5); }

        public static long Ms(DateTime local) { return new DateTimeOffset(local).ToUnixTimeMilliseconds(); }
        public static DateTime Local(long ms) { return DateTimeOffset.FromUnixTimeMilliseconds(ms).LocalDateTime; }
        static long MeiaNoite(long ms) { var d = Local(ms); return Ms(new DateTime(d.Year, d.Month, d.Day, 0, 0, 0, DateTimeKind.Local)); }
        static long SomaDias(long ms, int n) { var d = Local(ms); return Ms(new DateTime(d.Year, d.Month, d.Day, 0, 0, 0, DateTimeKind.Local).AddDays(n)); }

        public static List<Trecho> LerTrechos(string texto)
        {
            var saida = new List<Trecho>();
            var json = new JavaScriptSerializer();
            foreach (var linha in (texto ?? "").Split('\n'))
            {
                if (linha.Trim() == "") continue;
                try
                {
                    var o = json.DeserializeObject(linha) as IDictionary<string, object>;
                    if (o == null) continue;
                    object a, b, app;
                    if (!o.TryGetValue("inicio", out a) || !o.TryGetValue("fim", out b)) continue;
                    DateTimeOffset ia, fb;
                    if (!DateTimeOffset.TryParse(Convert.ToString(a), CultureInfo.InvariantCulture, DateTimeStyles.None, out ia)) continue;
                    if (!DateTimeOffset.TryParse(Convert.ToString(b), CultureInfo.InvariantCulture, DateTimeStyles.None, out fb)) continue;
                    long inicio = ia.ToUnixTimeMilliseconds(), fim = fb.ToUnixTimeMilliseconds();
                    if (fim <= inicio) continue;
                    saida.Add(new Trecho { inicio = inicio, fim = fim, app = o.TryGetValue("app", out app) && app != null ? Convert.ToString(app) : "?" });
                }
                catch (Exception) { /* linha quebrada: pula */ }
            }
            return saida;
        }

        // segundos de foco dentro de [a, b)
        public static long SomaEntre(IEnumerable<Trecho> trechos, long a, long b)
        {
            double ms = 0;
            foreach (var t in trechos) ms += Math.Max(0, Math.Min(t.fim, b) - Math.Max(t.inicio, a));
            return Arred(ms / 1000.0);
        }

        class Balde { public string rotulo; public long a, b; }

        static void Periodo(string tipo, long agora, out long inicio, out long anteriorInicio, out List<Balde> baldes)
        {
            long hoje = MeiaNoite(agora);
            var d = Local(agora);
            baldes = new List<Balde>();
            if (tipo == "dia")
            {
                for (int h = 0; h < 24; h++) baldes.Add(new Balde { rotulo = h.ToString(CultureInfo.InvariantCulture), a = hoje + h * 3600000L, b = hoje + (h + 1) * 3600000L });
                inicio = hoje; anteriorInicio = SomaDias(hoje, -1);
                return;
            }
            if (tipo == "semana")
            {
                long segunda = SomaDias(hoje, -(((int)d.DayOfWeek + 6) % 7));
                for (int i = 0; i < 7; i++) baldes.Add(new Balde { rotulo = DIAS[i], a = SomaDias(segunda, i), b = SomaDias(segunda, i + 1) });
                inicio = segunda; anteriorInicio = SomaDias(segunda, -7);
                return;
            }
            var primeiro = new DateTime(d.Year, d.Month, 1, 0, 0, 0, DateTimeKind.Local);
            inicio = Ms(primeiro);
            int ultimo = DateTime.DaysInMonth(d.Year, d.Month);
            for (int dia = 1; dia <= ultimo; dia += 7)
            {
                int fim = Math.Min(dia + 6, ultimo);
                baldes.Add(new Balde { rotulo = dia + "–" + fim, a = SomaDias(inicio, dia - 1), b = SomaDias(inicio, fim) });
            }
            anteriorInicio = Ms(primeiro.AddMonths(-1));
        }

        public static Resumo Resumir(List<Trecho> trechos, string tipo, long agora)
        {
            long inicio, anteriorInicio;
            List<Balde> baldes;
            Periodo(tipo, agora, out inicio, out anteriorInicio, out baldes);
            var r = new Resumo();
            r.total = SomaEntre(trechos, inicio, agora);
            r.anterior = SomaEntre(trechos, anteriorInicio, Math.Min(anteriorInicio + (agora - inicio), inicio));
            foreach (var x in baldes) r.barras.Add(new Barra { rotulo = x.rotulo, seg = SomaEntre(trechos, x.a, Math.Min(x.b, agora)) });
            var ordem = new List<string>();
            var porApp = new Dictionary<string, long>();
            foreach (var t in trechos)
            {
                long s = SomaEntre(new[] { t }, inicio, agora);
                if (s == 0) continue;
                if (!porApp.ContainsKey(t.app)) { porApp[t.app] = 0; ordem.Add(t.app); }
                porApp[t.app] += s;
            }
            // sort estável, como o do JS: empate fica na ordem em que apareceu
            r.apps = ordem.Select((app, i) => new { app, i }).OrderByDescending(x => porApp[x.app]).ThenBy(x => x.i)
                .Select(x => new TempoApp { app = x.app, seg = porApp[x.app] }).ToList();
            r.variacao = r.anterior > 0 ? Arred(((double)(r.total - r.anterior) / r.anterior) * 100) : (long?)null;
            return r;
        }

        // dias seguidos com pelo menos minSeg de foco; hoje vazio ainda não quebra a sequência
        public static int DiasSeguidos(List<Trecho> trechos, long agora, long minSeg = 25 * 60)
        {
            long dia = MeiaNoite(agora);
            int n = 0;
            if (SomaEntre(trechos, dia, agora) < minSeg) dia = SomaDias(dia, -1);
            while (n < 3650 && SomaEntre(trechos, dia, SomaDias(dia, 1)) >= minSeg)
            {
                n++;
                dia = SomaDias(dia, -1);
            }
            return n;
        }

        public static string Duracao(long seg)
        {
            long m = seg / 60, h = m / 60;
            return h > 0 ? string.Format("{0}h {1:00}m", h, m % 60) : string.Format("{0} min", m);
        }
    }

    public class Janela { public string classe; public string nome; }

    public class Sinais
    {
        public bool ligado, ativo = true, travado, dormindo;
        public Janela janela;
    }

    // nucleo/trechos.js
    public class Contador
    {
        public class Aberto { public long inicio; public string app; }
        public Aberto aberto;
        readonly int minSeg;
        public Contador(int minSeg = 10) { this.minSeg = minSeg; }

        public static string NomeDoApp(Janela janela, Config config)
        {
            var classe = (janela == null || janela.classe == null ? "" : janela.classe).ToLowerInvariant();
            if (classe == "") return "Área de trabalho";
            foreach (var a in config.apps) if (classe.Contains(a.classe.ToLowerInvariant())) return a.nome;
            foreach (var n in config.navegadores) if (classe.Contains(n.ToLowerInvariant())) return "Navegador";
            if (!string.IsNullOrEmpty(janela.nome)) return janela.nome;
            var nome = janela.classe.Split('.').Last().Split('_')[0];
            return nome.Length == 0 ? nome : char.ToUpperInvariant(nome[0]) + nome.Substring(1);
        }

        public static string AppAgora(Sinais s, Config config)
        {
            if (!s.ligado || !s.ativo || s.travado || s.dormindo) return null;
            return NomeDoApp(s.janela, config);
        }

        // app = o que conta agora (null = nada conta). fimMs recua o fim (ficou parado há X min).
        public Trecho Atualizar(string app, long agoraMs, long fimMs)
        {
            Trecho fechado = null;
            if (aberto != null && aberto.app != app)
            {
                long fim = Math.Max(aberto.inicio, Math.Min(fimMs, agoraMs));
                long seg = Stats.Arred((fim - aberto.inicio) / 1000.0);
                if (seg >= minSeg) fechado = new Trecho { inicio = aberto.inicio, fim = fim, app = aberto.app, seg = seg };
                aberto = null;
            }
            if (aberto == null && app != null) aberto = new Aberto { inicio = agoraMs, app = app };
            return fechado;
        }

        public Trecho Atualizar(string app, long agoraMs) { return Atualizar(app, agoraMs, agoraMs); }

        public long SegundosAbertos(long agoraMs)
        {
            return aberto != null ? Math.Max(0, Stats.Arred((agoraMs - aberto.inicio) / 1000.0)) : 0;
        }

        public static Trecho Recuperar(object salvo, int minSeg = 10)
        {
            var d = salvo as IDictionary<string, object>;
            if (d == null) return null;
            object app, ini, fim;
            if (!d.TryGetValue("app", out app) || !(app is string)) return null;
            if (!d.TryGetValue("inicio", out ini) || !d.TryGetValue("fim", out fim)) return null;
            if (!Numero(ini) || !Numero(fim)) return null;
            long i = Convert.ToInt64(ini, CultureInfo.InvariantCulture), f = Convert.ToInt64(fim, CultureInfo.InvariantCulture);
            long seg = Stats.Arred((f - i) / 1000.0);
            return seg >= minSeg ? new Trecho { inicio = i, fim = f, app = (string)app, seg = seg } : null;
        }

        static bool Numero(object o) { return o is int || o is long || o is double || o is decimal; }

        public static string IsoLocal(long ms)
        {
            var d = Stats.Local(ms);
            var off = TimeZoneInfo.Local.GetUtcOffset(d);
            var a = off.Duration();
            return d.ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture) +
                (off < TimeSpan.Zero ? "-" : "+") + string.Format("{0:00}:{1:00}", (int)a.TotalHours, a.Minutes);
        }

        public static string ParaLinha(Trecho t)
        {
            return new JavaScriptSerializer().Serialize(new Dictionary<string, object> {
                { "inicio", IsoLocal(t.inicio) }, { "fim", IsoLocal(t.fim) }, { "app", t.app }, { "seg", t.seg } });
        }
    }
}
