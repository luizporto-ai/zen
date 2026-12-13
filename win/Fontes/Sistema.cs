// Arquivos do Zen em %LOCALAPPDATA%\Zen e a conversa com o serviço (que é quem escreve no hosts).
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Pipes;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;

namespace Zen
{
    public static class Dados
    {
        // ZEN_DADOS só pra teste (CI, autoteste); o normal é a pasta do usuário
        public static readonly string PASTA = !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("ZEN_DADOS"))
            ? Environment.GetEnvironmentVariable("ZEN_DADOS")
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Zen");

        static string Caminho(string nome) { return Path.Combine(PASTA, nome); }

        public static string LerTexto(string nome)
        {
            try { return File.ReadAllText(Caminho(nome), Encoding.UTF8); }
            catch (Exception) { return ""; }
        }

        public static object LerJson(string nome)
        {
            try { return new JavaScriptSerializer().DeserializeObject(LerTexto(nome)); }
            catch (Exception) { return null; }
        }

        // grava num temporário e troca: luz caindo no meio não deixa arquivo pela metade
        public static void GravarJson(string nome, object obj)
        {
            Directory.CreateDirectory(PASTA);
            var texto = obj == null ? "null\n" : new JavaScriptSerializer().Serialize(obj) + "\n";
            var tmp = Caminho(nome + ".tmp");
            File.WriteAllText(tmp, texto, new UTF8Encoding(false));
            if (File.Exists(Caminho(nome))) File.Replace(tmp, Caminho(nome), null);
            else File.Move(tmp, Caminho(nome));
        }

        public static void AnexarLinha(string nome, string linha)
        {
            Directory.CreateDirectory(PASTA);
            using (var s = new FileStream(Caminho(nome), FileMode.Append, FileAccess.Write, FileShare.Read))
            {
                var b = new UTF8Encoding(false).GetBytes(linha + "\n");
                s.Write(b, 0, b.Length);
                s.Flush(true);
            }
        }
    }

    public class FalhaNoServico : Exception
    {
        public FalhaNoServico(string msg) : base(msg) { }
    }

    public static class Bloqueio
    {
        // ler o hosts não precisa de privilégio: se o bloco está lá, o Modo Code está ligado
        public static bool EstaTrancado()
        {
            try { return Hosts.Bloco(File.ReadAllText(Ajudante.HOSTS_REAL, Encoding.UTF8)) != null; }
            catch (Exception) { return false; }
        }

        // uma linha pro serviço, uma linha de volta: "0 <saída>" ou "2 <motivo>"
        public static string Pedir(string linha)
        {
            try
            {
                using (var c = new NamedPipeClientStream(".", Servico.CANO, PipeDirection.InOut, PipeOptions.None,
                    System.Security.Principal.TokenImpersonationLevel.Identification))
                {
                    c.Connect(4000);
                    var b = new UTF8Encoding(false).GetBytes(linha + "\n");
                    c.Write(b, 0, b.Length);
                    c.Flush();
                    var r = new StreamReader(c, new UTF8Encoding(false)).ReadLine() ?? "2 o serviço não respondeu";
                    if (r.StartsWith("0 ")) return r.Substring(2).Replace("\t", "\n");
                    throw new FalhaNoServico(r.Length > 2 ? r.Substring(2) : r);
                }
            }
            catch (TimeoutException) { throw new FalhaNoServico("o serviço do Zen não está rodando"); }
            catch (IOException e) { throw new FalhaNoServico("o serviço do Zen não respondeu: " + e.Message); }
            catch (UnauthorizedAccessException) { throw new FalhaNoServico("este usuário não é o que instalou o Zen"); }
        }

        public static void Trancar(IEnumerable<string> sites) { Pedir("on " + string.Join(" ", Sites.Expandir(sites))); }
        public static void PedirDesligar() { Pedir("pedir-off"); }
        public static void Destrancar() { Pedir("off"); }

        // o motivo pra não bloquear (atualização, certificado, antivírus...) ou null; a palavra final é do serviço
        public static string Protecao(string dominio) { return Hosts.Protecao(dominio, new HashSet<string>()); }

        // Firefox com DNS seguro (TRR) só relê o hosts quando reinicia: vale avisar
        public static bool FirefoxComDnsSeguro()
        {
            try
            {
                var raiz = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Mozilla\Firefox\Profiles");
                if (!Directory.Exists(raiz)) return false;
                foreach (var perfil in Directory.GetDirectories(raiz))
                {
                    var prefs = Path.Combine(perfil, "prefs.js");
                    if (!File.Exists(prefs)) continue;
                    foreach (var l in File.ReadLines(prefs))
                        if (l.Contains("\"network.trr.mode\"") && (l.Contains(", 2)") || l.Contains(", 3)"))) return true;
                }
            }
            catch (Exception) { }
            return false;
        }
    }
}
