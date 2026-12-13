// Serviço do Zen no Windows: roda como SYSTEM e é o único que escreve no hosts.
// O app da bandeja (sem privilégio) fala com ele por um named pipe que SÓ o usuário que instalou abre.
// Cada pedido é uma linha com o mesmo protocolo do ajudante ("on a.com b.com", "pedir-off", "off", "status");
// a resposta é "0 <saída>" ou "2 <motivo>". Toda regra (validação, protegidos, espera de 55 s, "ligado só
// acrescenta") mora no Ajudante, igual no Linux e no Mac: quem fala direto com o pipe também espera.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Pipes;
using System.Security.AccessControl;
using System.Security.Principal;
using System.ServiceProcess;
using System.Text;
using System.Threading;

namespace Zen
{
    public class Servico : ServiceBase
    {
        public const string NOME = "Zen";
        public const string CANO = "zen";
        const int LINHA_MAX = 64 * 1024;

        readonly SecurityIdentifier dono;
        Thread laco;
        FileSystemWatcher vigia;
        volatile bool parando;
        List<string> ultimaLista;          // o que estava trancado, pra regravar se apagarem
        readonly Queue<DateTime> regravacoes = new Queue<DateTime>();
        Timer adiado;

        public Servico(SecurityIdentifier dono)
        {
            this.dono = dono;
            ServiceName = NOME;
            CanStop = true;
        }

        public static int Main(string[] args)
        {
            // o sc.exe create passa o SID de quem instalou: "ZenServico.exe S-1-5-21-..."
            SecurityIdentifier dono;
            try { dono = new SecurityIdentifier(args.Length > 0 ? args[0] : ""); }
            catch (ArgumentException) { Console.Error.WriteLine("uso: ZenServico.exe <SID do usuário>"); return 2; }
            if (Environment.UserInteractive)
            {
                Console.Error.WriteLine("Isto é um serviço do Windows: quem liga é o instalar.ps1.");
                return 2;
            }
            ServiceBase.Run(new Servico(dono));
            return 0;
        }

        protected override void OnStart(string[] args)
        {
            parando = false;
            List<string> atual;
            if (Ajudante.DoAmbiente().Ligado(out atual)) ultimaLista = atual;
            laco = new Thread(Atender) { IsBackground = true, Name = "cano" };
            laco.Start();
            var pasta = Path.GetDirectoryName(Ajudante.HOSTS_REAL);
            vigia = new FileSystemWatcher(pasta, "hosts") { NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size };
            FileSystemEventHandler mudou = (o, e) => Adiar();
            vigia.Changed += mudou;
            vigia.Created += mudou;
            vigia.Renamed += (o, e) => Adiar();
            vigia.EnableRaisingEvents = true;
        }

        protected override void OnStop()
        {
            parando = true;
            if (vigia != null) vigia.Dispose();
            // destrava o laço que está esperando conexão
            try { using (var c = new NamedPipeClientStream(".", CANO)) c.Connect(500); } catch (Exception) { }
        }

        static PipeSecurity Permissoes(SecurityIdentifier dono)
        {
            var ps = new PipeSecurity();
            ps.SetAccessRuleProtection(true, false);  // sem herança: só quem está aqui
            ps.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), PipeAccessRights.FullControl, AccessControlType.Allow));
            ps.AddAccessRule(new PipeAccessRule(dono, PipeAccessRights.ReadWrite, AccessControlType.Allow));
            return ps;
        }

        void Atender()
        {
            var seguranca = Permissoes(dono);
            while (!parando)
            {
                try
                {
                    using (var cano = new NamedPipeServerStream(CANO, PipeDirection.InOut, 1, PipeTransmissionMode.Byte, PipeOptions.None, 4096, 4096, seguranca))
                    {
                        cano.WaitForConnection();
                        if (parando) return;
                        var leitor = new StreamReader(cano, new UTF8Encoding(false), false, 4096, true);
                        var linha = LerLinha(leitor);
                        var resposta = linha == null ? "2 pedido grande demais" : Responder(linha);
                        var bytes = new UTF8Encoding(false).GetBytes(resposta + "\n");
                        cano.Write(bytes, 0, bytes.Length);
                        cano.Flush();
                        try { cano.WaitForPipeDrain(); } catch (IOException) { }
                    }
                }
                catch (IOException) { Thread.Sleep(200); }          // cliente caiu no meio: segue
                catch (UnauthorizedAccessException) { Thread.Sleep(1000); }
            }
        }

        static string LerLinha(StreamReader r)
        {
            var sb = new StringBuilder();
            int c;
            while ((c = r.Read()) != -1 && c != '\n')
            {
                if (sb.Length >= LINHA_MAX) return null;
                if (c != '\r') sb.Append((char)c);
            }
            return sb.ToString();
        }

        string Responder(string linha)
        {
            var args = linha.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            if (args.Length > 0 && args[0] == "checar") return "2 use o checar pela linha de comando";
            using (var trava = new Mutex(false, Ajudante.TRAVA))
            {
                try { trava.WaitOne(); } catch (AbandonedMutexException) { }
                try
                {
                    var ajudante = Ajudante.DoAmbiente();
                    var avisos = new List<string>();
                    var saida = ajudante.Executar(args, avisos);
                    List<string> atual;
                    ultimaLista = ajudante.Ligado(out atual) ? atual : null;
                    if (avisos.Count > 0) saida += "\n" + string.Join("\n", avisos);
                    return "0 " + saida.Replace("\n", "\t");
                }
                catch (Recusa e) { return "2 " + e.Message; }
                catch (Exception e) { return "2 erro no serviço: " + e.Message; }
                finally { trava.ReleaseMutex(); }
            }
        }

        // várias notificações chegam juntas: espera 2 s e olha uma vez
        void Adiar()
        {
            if (adiado != null) adiado.Dispose();
            adiado = new Timer(o => Conferir(), null, 2000, Timeout.Infinite);
        }

        void Conferir()
        {
            var lista = ultimaLista;
            if (lista == null || parando) return;
            using (var trava = new Mutex(false, Ajudante.TRAVA))
            {
                try { trava.WaitOne(); } catch (AbandonedMutexException) { }
                try
                {
                    var ajudante = Ajudante.DoAmbiente();
                    List<string> atual;
                    if (ajudante.Ligado(out atual)) return;
                    // no máximo 3 vezes em 10 min: se um antivírus insiste, não briga com ele em laço
                    while (regravacoes.Count > 0 && DateTime.UtcNow - regravacoes.Peek() > TimeSpan.FromMinutes(10)) regravacoes.Dequeue();
                    if (regravacoes.Count >= 3) { EventLog.WriteEntry("O hosts foi limpo de novo; parei de regravar por 10 min.", System.Diagnostics.EventLogEntryType.Warning); return; }
                    regravacoes.Enqueue(DateTime.UtcNow);
                    ajudante.Reaplicar(lista);
                    EventLog.WriteEntry("Alguém apagou o bloco do Zen com o Modo Code ligado; regravei.", System.Diagnostics.EventLogEntryType.Information);
                }
                catch (Exception e) { EventLog.WriteEntry("Não consegui conferir o hosts: " + e.Message, System.Diagnostics.EventLogEntryType.Warning); }
                finally { trava.ReleaseMutex(); }
            }
        }
    }
}
