// ZenAutoteste.exe <vetores.json> [pasta-dos-retratos]   (build.ps1 -Testes)
// 1. Confere que o núcleo em C# dá o mesmo que o nucleo/ em JS (vetores gerados por scripts/vetores.mjs).
// 2. Desenha cada tela do painel em PNG, pra dar pra ver o visual sem um Windows na mão (CI → artefatos).
using System;
using System.Collections;
using System.Collections.Generic;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;

namespace Zen
{
    public static class Autoteste
    {
        static int falhas, ok;

        static void Igual(object esperado, object obtido, string nome)
        {
            string a = Norm(esperado), b = Norm(obtido);
            if (a == b) { ok++; return; }
            falhas++;
            Console.WriteLine("FALHOU " + nome + "\n  esperado: " + a + "\n  obtido:   " + b);
        }

        // texto canônico pra comparar o que veio do JSON com o que o C# calculou
        static string Norm(object o)
        {
            if (o == null) return "null";
            if (o is string) return "\"" + o + "\"";
            if (o is bool) return (bool)o ? "true" : "false";
            if (o is int || o is long || o is decimal || o is double) return Convert.ToDecimal(o, CultureInfo.InvariantCulture).ToString("0.######", CultureInfo.InvariantCulture);
            var d = o as IDictionary<string, object>;
            if (d != null) return "{" + string.Join(",", d.Keys.OrderBy(k => k, StringComparer.Ordinal).Select(k => k + ":" + Norm(d[k]))) + "}";
            var e = o as IEnumerable;
            if (e != null) return "[" + string.Join(",", e.Cast<object>().Select(Norm)) + "]";
            return o.ToString();
        }

        static object[] L(object o) { return ((IEnumerable)o).Cast<object>().ToArray(); }
        static long N(object o) { return Convert.ToInt64(o, CultureInfo.InvariantCulture); }

        [STAThread]
        public static int Main(string[] args) { return Rodar(args); }

        public static int Rodar(string[] args)
        {
            Console.OutputEncoding = new UTF8Encoding(false);
            if (args.Length < 1) { Console.WriteLine("uso: ZenAutoteste.exe <vetores.json> [pasta-dos-retratos]"); return 2; }
            var json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            var v = (IDictionary<string, object>)json.DeserializeObject(File.ReadAllText(args[0], Encoding.UTF8));

            foreach (var x in L(v["normalizar"])) { var p = L(x); Igual(p[1], Sites.Normalizar((string)p[0]), "normalizar " + p[0]); }
            foreach (var x in L(v["expandir"])) { var p = L(x); Igual(p[1], Sites.Expandir(L(p[0]).Cast<string>()), "expandir"); }
            foreach (var x in L(v["duracao"])) { var p = L(x); Igual(p[1], Stats.Duracao(N(p[0])), "duracao " + p[0]); }

            var trechos = Stats.LerTrechos((string)v["historico"]);
            Igual(v["nTrechos"], trechos.Count, "lerTrechos");
            foreach (var x in L(v["soma"])) { var p = L(x); Igual(p[2], Stats.SomaEntre(trechos, N(p[0]), N(p[1])), "somaEntre"); }
            foreach (var x in L(v["resumos"]))
            {
                var r = (IDictionary<string, object>)x;
                var s = Stats.Resumir(trechos, (string)r["tipo"], N(r["agora"]));
                string nome = "resumo " + r["tipo"] + " " + r["agora"];
                Igual(r["total"], s.total, nome + " total");
                Igual(r["anterior"], s.anterior, nome + " anterior");
                Igual(r["variacao"], s.variacao, nome + " variacao");
                Igual(r["barras"], s.barras.Select(b => new object[] { b.rotulo, b.seg }), nome + " barras");
                Igual(r["apps"], s.apps.Select(a => new object[] { a.app, a.seg }), nome + " apps");
            }
            foreach (var x in L(v["dias"])) { var p = L(x); Igual(p[1], Stats.DiasSeguidos(trechos, N(p[0])), "diasSeguidos " + p[0]); }

            var cfg = Config.Mesclar(v["config"]);
            foreach (var x in L(v["nomeDoApp"]))
            {
                var p = L(x);
                var j = (IDictionary<string, object>)p[0];
                object nome;
                var janela = new Janela { classe = (string)j["classe"], nome = j.TryGetValue("nome", out nome) ? (string)nome : null };
                Igual(p[1], Contador.NomeDoApp(janela, cfg), "nomeDoApp " + janela.classe);
            }
            var c = new Contador();
            foreach (var x in L(v["contador"]))
            {
                var p = (IDictionary<string, object>)x;
                var f = c.Atualizar((string)p["app"], N(p["agora"]), N(p["fim"]));
                Igual(p["fechado"], f == null ? null : new object[] { f.inicio, f.fim, f.app, f.seg }, "contador " + p["agora"]);
                Igual(p["abertos"], c.SegundosAbertos(N(p["agora"]) + 5000), "contador abertos " + p["agora"]);
            }
            foreach (var x in L(v["recuperar"]))
            {
                var p = L(x);
                var r = Contador.Recuperar(p[0]);
                Igual(p[1], r == null ? null : new object[] { r.inicio, r.fim, r.app, r.seg }, "recuperar " + Norm(p[0]));
            }
            foreach (var x in L(v["mesclar"]))
            {
                var p = L(x);
                var m = Config.Mesclar(p[0]).ParaJson();
                Igual(p[1], m, "mesclar " + Norm(p[0]));
            }
            foreach (var x in L(v["isoLocal"])) { var p = L(x); Igual(p[1], Contador.IsoLocal(N(p[0])), "isoLocal " + p[0]); }

            // o que o app grava, o JS lê de volta igual
            var t0 = new Trecho { inicio = N(L(L(v["isoLocal"])[0])[0]), app = "Área de trabalho \"teste\"" };
            t0.fim = t0.inicio + 90000; t0.seg = 90;
            var lido = Stats.LerTrechos(Contador.ParaLinha(t0));
            Igual(new object[] { t0.inicio, t0.fim, t0.app }, lido.Select(t => new object[] { t.inicio, t.fim, t.app }).FirstOrDefault(), "paraLinha → lerTrechos");

            // a flor e os ícones não quebram em nenhum tamanho
            foreach (var cara in new[] { "foco", "duvida", "triste", "dorme", "pisca" })
                foreach (var lado in new[] { 16, 20, 24, 32, 256 })
                    using (var ic = Flor.Icone(cara, lado)) Igual(lado, ic.Width, "ícone " + cara + " " + lado);

            Console.WriteLine(string.Format("autoteste: {0} ok, {1} falhas", ok, falhas));
            int codigo = falhas == 0 ? 0 : 1;
            if (args.Length > 1)
            {
                try { Retratos(args[1], (string)v["historico"]); }
                catch (Exception e) { Console.WriteLine("FALHOU retratos: " + e); codigo = 1; }
            }
            Console.WriteLine("saindo com " + codigo);
            Console.Out.Flush();
            Environment.Exit(codigo);   // sem esperar o resto (ganchos do Windows, timers) desmontar
            return codigo;
        }

        // desenha as telas com um histórico de exemplo, sem tocar no hosts nem no serviço
        static void Retratos(string pasta, string historico)
        {
            Directory.CreateDirectory(pasta);
            Directory.CreateDirectory(Dados.PASTA);
            File.WriteAllText(Path.Combine(Dados.PASTA, "foco.jsonl"), historico, new UTF8Encoding(false));
            var c = new Controle();
            var p = new Painel(c);
            Action<string> salvar = nome =>
            {
                using (var bmp = p.Retrato()) bmp.Save(Path.Combine(pasta, nome + ".png"), ImageFormat.Png);
                Console.WriteLine("retrato " + nome);
            };
            c.FingirLigado(false); c.aba = "foco"; salvar("1-desligado");
            c.FingirLigado(true); salvar("2-ligado-foco");
            c.aba = "stats"; c.periodo = "semana"; salvar("3-stats-semana");
            c.periodo = "dia"; salvar("4-stats-hoje");
            c.periodo = "mes"; salvar("5-stats-mes");
            c.aba = "bloqueios"; salvar("6-bloqueios-ligado");
            c.FingirLigado(false); salvar("7-bloqueios-desligado");
            c.FingirLigado(true); c.aba = "foco";
            c.tela = Controle.Tela.Pergunta; salvar("8-pergunta");
            c.tela = Controle.Tela.Certeza; c.restante = 42; salvar("9-certeza");
            c.restante = 0; salvar("10-certeza-pronto");
            c.tela = Controle.Tela.Principal; c.aviso = "Desliguei o Modo Code: o PC ficou 5 min parado. Quando voltar, é só ligar de novo."; c.FingirLigado(false); salvar("11-aviso");
            foreach (var cara in new[] { "foco", "dorme", "duvida", "triste" })
                using (var bmp = Flor.Imagem(cara, 128)) bmp.Save(Path.Combine(pasta, "zen-" + cara + ".png"), ImageFormat.Png);
            using (var ic = Flor.Icone("foco", 16)) using (var b = ic.ToBitmap()) b.Save(Path.Combine(pasta, "icone-16.png"), ImageFormat.Png);
            c.foco.Dispose();
        }
    }
}
