// O cérebro do app, igual ao extension.js do GNOME e ao Controle.swift do Mac: liga e desliga o Modo Code,
// conta o foco, desliga sozinho com o PC parado e recupera o trecho de quando o PC apagou.
// O hosts é a verdade: se o bloco está lá, o modo está ligado.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Zen
{
    // Escuta o Windows (janela em foco, parado, tela travada, suspensão) e corta o tempo em trechos.
    public class Foco : IDisposable
    {
        delegate void WinEventDelegate(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint tempo);
        [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEventDelegate fn, uint pid, uint tid, uint flags);
        [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr hook);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acesso, bool herda, uint pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint flags, StringBuilder nome, ref uint tam);
        [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
        [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO li);
        [DllImport("kernel32.dll")] static extern uint GetTickCount();

        const uint EVENT_SYSTEM_FOREGROUND = 3, WINEVENT_OUTOFCONTEXT = 0, PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;

        readonly Config config;
        readonly Action<Trecho> aoFechar;
        public Action QuaseParado, Parado, Voltou;
        readonly Contador contador = new Contador();
        readonly Sinais sinais = new Sinais();
        readonly long paradoMs;
        readonly WinEventDelegate gancho;    // guardado: o GC não pode levar o delegate do hook
        IntPtr idGancho;
        readonly Timer relogio = new Timer();
        readonly Dictionary<string, Janela> cache = new Dictionary<string, Janela>(StringComparer.OrdinalIgnoreCase);
        long segModo;
        bool avisouQuase, avisouParado;

        public Foco(Config config, Action<Trecho> aoFechar)
        {
            this.config = config;
            this.aoFechar = aoFechar;
            paradoMs = config.minutosAteDesligar * 60000L;
            sinais.ativo = MsParado() < paradoMs;
            gancho = (h, ev, hwnd, o, c, t, tempo) => TrocouJanela();
            idGancho = SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, IntPtr.Zero, gancho, 0, 0, WINEVENT_OUTOFCONTEXT);
            SystemEvents.SessionSwitch += Sessao;
            SystemEvents.PowerModeChanged += Energia;
            // parado não chega por evento no Windows: confere a cada 15 s, e só com o modo ligado
            relogio.Interval = 15000;
            relogio.Tick += (o, e) => ConferirParado();
            TrocouJanela();
        }

        public static long Agora() { return DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(); }

        // há quanto tempo ninguém mexe no mouse nem no teclado
        public static long MsParado()
        {
            var li = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO)) };
            if (!GetLastInputInfo(ref li)) return 0;
            return unchecked(GetTickCount() - li.dwTime);   // uint: dá a volta certa depois de 49 dias
        }

        public long UltimoMovimento() { return Agora() - MsParado(); }

        void ConferirParado()
        {
            long parado = MsParado();
            if (parado < paradoMs - 60000)
            {
                if (avisouQuase || !sinais.ativo)
                {
                    avisouQuase = avisouParado = false;
                    sinais.ativo = true;
                    Recalcular(Agora());
                    if (Voltou != null) Voltou();
                }
                return;
            }
            // 1 min antes: o serviço só desliga 55 s depois de um pedido, então o pedido sai agora
            if (!avisouQuase) { avisouQuase = true; if (QuaseParado != null) QuaseParado(); }
            if (parado >= paradoMs && !avisouParado)
            {
                avisouParado = true;
                sinais.ativo = false;
                long agora = Agora();
                Recalcular(agora, agora - parado);
                if (Parado != null) Parado();
            }
        }

        void Sessao(object o, SessionSwitchEventArgs e)
        {
            if (e.Reason == SessionSwitchReason.SessionLock || e.Reason == SessionSwitchReason.ConsoleDisconnect || e.Reason == SessionSwitchReason.RemoteDisconnect)
            {
                // a tela travou depois de um tempo parado: o trecho termina no último movimento
                long agora = Agora(), parado = MsParado();
                sinais.travado = true;
                Recalcular(agora, parado >= 60000 ? agora - parado : agora);
            }
            else if (e.Reason == SessionSwitchReason.SessionUnlock || e.Reason == SessionSwitchReason.ConsoleConnect || e.Reason == SessionSwitchReason.RemoteConnect)
            {
                sinais.travado = false;
                Recalcular(Agora());
                ConferirParado();
            }
        }

        void Energia(object o, PowerModeChangedEventArgs e)
        {
            if (e.Mode == PowerModes.Suspend) { sinais.dormindo = true; Recalcular(Agora()); }
            else if (e.Mode == PowerModes.Resume) { sinais.dormindo = false; Recalcular(Agora()); ConferirParado(); }
        }

        Janela JanelaEmFoco()
        {
            var hwnd = GetForegroundWindow();
            if (hwnd == IntPtr.Zero) return null;
            uint pid;
            GetWindowThreadProcessId(hwnd, out pid);
            var h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
            if (h == IntPtr.Zero) return new Janela { classe = "", nome = null };
            try
            {
                var sb = new StringBuilder(1024);
                uint tam = (uint)sb.Capacity;
                if (!QueryFullProcessImageName(h, 0, sb, ref tam)) return new Janela { classe = "" };
                var caminho = sb.ToString();
                Janela j;
                if (cache.TryGetValue(caminho, out j)) return j;
                string nome = null;
                try { nome = FileVersionInfo.GetVersionInfo(caminho).FileDescription; } catch (Exception) { }
                var exe = Path.GetFileNameWithoutExtension(caminho);
                // a área de trabalho e a barra de tarefas são o explorer: conta como área de trabalho
                j = string.Equals(exe, "explorer", StringComparison.OrdinalIgnoreCase)
                    ? new Janela { classe = "", nome = null }
                    : new Janela { classe = exe, nome = string.IsNullOrWhiteSpace(nome) ? null : nome.Trim() };
                if (cache.Count > 200) cache.Clear();
                cache[caminho] = j;
                return j;
            }
            finally { CloseHandle(h); }
        }

        void TrocouJanela()
        {
            sinais.janela = JanelaEmFoco();
            Recalcular(Agora());
        }

        void Recalcular(long agora) { Recalcular(agora, agora); }

        void Recalcular(long agora, long fim)
        {
            var fechado = contador.Atualizar(Contador.AppAgora(sinais, config), agora, fim);
            if (fechado == null) return;
            segModo += fechado.seg;
            try { aoFechar(fechado); }
            catch (Exception e) { Trace.WriteLine("[zen] não consegui gravar o trecho: " + e.Message); }
        }

        // segBase = foco já contado neste modo antes de o app reabrir (login, reinício)
        public void Ligar(long segBase)
        {
            segModo = segBase;
            sinais.ligado = true;
            sinais.ativo = MsParado() < paradoMs;
            avisouQuase = avisouParado = false;
            relogio.Start();
            Recalcular(Agora());
        }

        public void Desligar()
        {
            sinais.ligado = false;
            relogio.Stop();
            Recalcular(Agora());
        }

        public long SegundosDoModo() { return segModo + contador.SegundosAbertos(Agora()); }

        public Trecho TrechoAberto()
        {
            var a = contador.aberto;
            return a == null ? null : new Trecho { inicio = a.inicio, fim = Agora(), app = a.app };
        }

        // desligando o PC: fecha o trecho agora (o processo pode morrer logo depois)
        public void Fechar()
        {
            long agora = Agora(), parado = MsParado();
            sinais.ligado = false;
            Recalcular(agora, parado >= paradoMs - 60000 ? agora - parado : agora);
        }

        public void Dispose()
        {
            relogio.Stop();
            relogio.Dispose();
            if (idGancho != IntPtr.Zero) UnhookWinEvent(idGancho);
            idGancho = IntPtr.Zero;
            SystemEvents.SessionSwitch -= Sessao;
            SystemEvents.PowerModeChanged -= Energia;
        }
    }

    public class Controle
    {
        public enum Tela { Principal, Pergunta, Certeza }
        public const int ESPERA_SEG = 60;

        public Tela tela = Tela.Principal;
        public string aba = "foco";
        public string periodo = "semana";
        public bool Ligado { get; private set; }
        public string aviso;
        public int restante = ESPERA_SEG;
        public Config config;
        public Foco foco;
        long inicio;
        long pedidoEm;                       // quando o pedir-off automático saiu (ms)
        readonly Timer minuto = new Timer { Interval = 60000 };
        readonly Timer espera = new Timer { Interval = 1000 };
        readonly Timer soltar = new Timer();
        public event Action Mudou = delegate { };

        public Controle()
        {
            config = Config.Mesclar(Dados.LerJson("config.json"));
            Dados.GravarJson("config.json", config.ParaJson());   // deixa o arquivo à mão (e já migrado)

            var salvo = Dados.LerJson("estado.json") as IDictionary<string, object>;
            bool trancado = Bloqueio.EstaTrancado();
            bool ligadoAntes = salvo != null && salvo.ContainsKey("ligado") && true.Equals(salvo["ligado"]);
            long inicioAntes = Numero(salvo, "inicio");
            long ultimoMovimento = Numero(salvo, "ultimoMovimento");
            long limite = config.minutosAteDesligar * 60000L;
            // voltou depois de ficar parado mais que o limite (PC desligado, app fechado): o modo acabou
            bool ficouFora = trancado && ultimoMovimento > 0 && Foco.Agora() - ultimoMovimento >= limite;
            Ligado = trancado && !ficouFora;
            inicio = Ligado ? (ligadoAntes && inicioAntes > 0 ? inicioAntes : Foco.Agora()) : 0;

            // o PC apagou com um trecho aberto: o último retrato dele (de no máximo 1 min atrás) entra no histórico
            var perdido = Contador.Recuperar(Dados.LerJson("aberto.json"));
            if (perdido != null) Dados.AnexarLinha("foco.jsonl", Contador.ParaLinha(perdido));
            Dados.GravarJson("aberto.json", null);

            foco = new Foco(config, t => { Dados.AnexarLinha("foco.jsonl", Contador.ParaLinha(t)); Dados.GravarJson("aberto.json", null); });
            foco.QuaseParado = PrepararDesligar;
            foco.Parado = DesligarSozinho;
            foco.Voltou = CancelarDesligar;
            if (Ligado) foco.Ligar(Stats.SomaEntre(Trechos(), inicio, Foco.Agora()));

            minuto.Tick += (o, e) => Minuto();
            espera.Tick += (o, e) => { restante--; if (restante <= 0) { restante = 0; espera.Stop(); } Mudou(); };
            soltar.Tick += (o, e) => Soltar();
            AjustarMinuto();
            if (ficouFora)
            {
                GravarEstado();
                aviso = TextoDesligou();
                SoltarSites();
            }
        }

        static long Numero(IDictionary<string, object> d, string k)
        {
            object v;
            if (d == null || !d.TryGetValue(k, out v) || v == null) return 0;
            try { return Convert.ToInt64(v, System.Globalization.CultureInfo.InvariantCulture); } catch (Exception) { return 0; }
        }

        string TextoDesligou()
        {
            return string.Format("Desliguei o Modo Code: o PC ficou {0} min parado. Quando voltar, é só ligar de novo.", config.minutosAteDesligar);
        }

        public List<Trecho> Trechos() { return Stats.LerTrechos(Dados.LerTexto("foco.jsonl")); }

        public List<Trecho> Historico()
        {
            var t = Trechos();
            var a = foco.TrechoAberto();
            if (a != null) t.Add(a);
            return t;
        }

        public long Segundos() { return foco.SegundosDoModo(); }

        // ---- ações das telas ----

        public void Ligar()
        {
            PararSoltar();
            try
            {
                Bloqueio.Trancar(config.sites);
                MudarEstado(true);
                foco.Ligar(0);
                aviso = Bloqueio.FirefoxComDnsSeguro()
                    ? "Trancado. O Firefox está com DNS seguro: fecha e abre ele pra o bloqueio pegar lá também."
                    : "Trancado. Recarrega as abas que já estavam abertas, aí o bloqueio pega nelas também.";
            }
            catch (FalhaNoServico e)
            {
                Trace.WriteLine("[zen] não consegui trancar: " + e.Message);
                aviso = "Não consegui trancar (" + e.Message + "). Roda o instalar.cmd de novo.";
            }
            tela = Tela.Principal;
            Mudou();
        }

        public void IrPara(Tela t)
        {
            espera.Stop();
            tela = t;
            if (t == Tela.Certeza)
            {
                restante = ESPERA_SEG;
                // o relógio que vale é o do serviço: sem esse pedido, o off de daqui a 60 s é recusado
                try { Bloqueio.PedirDesligar(); } catch (FalhaNoServico e) { Trace.WriteLine("[zen] pedido de desligar: " + e.Message); }
                espera.Start();
            }
            Mudou();
        }

        // "Desisti, volto": o on de novo grava o bloco sem o pedido, que deixa de valer
        public void Desistir()
        {
            espera.Stop();
            tela = Tela.Principal;
            if (Ligado)
            {
                try { Bloqueio.Trancar(config.sites); } catch (FalhaNoServico e) { Trace.WriteLine("[zen] desistir: " + e.Message); }
            }
            Mudou();
        }

        // só pro autoteste desenhar as telas com o modo ligado, sem serviço
        public void FingirLigado(bool v) { Ligado = v; }

        public void Desligar()
        {
            if (restante > 0) return;
            try
            {
                Bloqueio.Destrancar();
                foco.Desligar();
                MudarEstado(false);
                aviso = "Destrancado. Quando quiser voltar, tô aqui.";
            }
            catch (FalhaNoServico e)
            {
                Trace.WriteLine("[zen] não consegui destrancar: " + e.Message);
                aviso = e.Message.Contains("espere") ? "Quase: espera mais uns segundos e tenta de novo."
                    : "Não consegui destrancar (" + e.Message + ").";
            }
            tela = Tela.Principal;
            Mudou();
        }

        // devolve a mensagem de erro, ou null se deu certo
        public string AdicionarSite(string entrada)
        {
            var d = Sites.Normalizar(entrada);
            if (d == null) return "Esse endereço não parece um site. Tenta algo tipo x.com.";
            var motivo = Bloqueio.Protecao(d);
            if (motivo != null) return string.Format("Não dá pra bloquear {0}: é {1}. Bloquear isso deixaria o PC inseguro.", d, motivo);
            if (!config.sites.Contains(d)) SalvarSites(new List<string>(config.sites) { d });
            return null;
        }

        public void TirarSite(string site)
        {
            if (Ligado) return;   // com o modo ligado não dá pra tirar site: seria um jeito de pular o atrito
            var l = new List<string>(config.sites);
            l.Remove(site);
            SalvarSites(l);
        }

        void SalvarSites(List<string> lista)
        {
            config.sites = lista;
            Dados.GravarJson("config.json", config.ParaJson());
            if (Ligado)
            {
                try { Bloqueio.Trancar(lista); }
                catch (FalhaNoServico) { aviso = "Salvei a lista, mas não consegui reaplicar o bloqueio agora."; }
            }
            Mudou();
        }

        // ---- desligar sozinho com o PC parado ----

        // 1 min antes do limite: pede ao serviço agora pra poder soltar os sites na hora certa
        void PrepararDesligar()
        {
            if (!Ligado) return;
            try { Bloqueio.PedirDesligar(); pedidoEm = Foco.Agora(); }
            catch (FalhaNoServico e) { Trace.WriteLine("[zen] pedido de desligar (parado): " + e.Message); }
        }

        // mexeu antes do limite: o modo continua, e o pedido sai do hosts (on de novo grava o bloco sem ele)
        void CancelarDesligar()
        {
            if (!Ligado || pedidoEm == 0) return;
            pedidoEm = 0;
            try { Bloqueio.Trancar(config.sites); } catch (FalhaNoServico e) { Trace.WriteLine("[zen] cancelar o desligar: " + e.Message); }
        }

        void DesligarSozinho()
        {
            if (!Ligado) return;
            foco.Desligar();
            MudarEstado(false);
            aviso = TextoDesligou();
            tela = Tela.Principal;
            SoltarSites();
            Mudou();
        }

        // o modo já aparece desligado; os sites soltam quando o serviço aceitar (55 s depois do pedido)
        void SoltarSites()
        {
            soltar.Stop();
            if (pedidoEm == 0 || Foco.Agora() - pedidoEm > 9 * 60000L)
            {
                try { Bloqueio.PedirDesligar(); pedidoEm = Foco.Agora(); }
                catch (FalhaNoServico e) { Trace.WriteLine("[zen] pedido de desligar (soltar): " + e.Message); pedidoEm = Foco.Agora(); }
            }
            soltar.Interval = (int)Math.Max(1000, pedidoEm + 56000 - Foco.Agora());
            soltar.Start();
        }

        void Soltar()
        {
            soltar.Stop();
            pedidoEm = 0;
            if (Ligado) return;
            try { Bloqueio.Destrancar(); } catch (FalhaNoServico e) { Trace.WriteLine("[zen] soltar os sites: " + e.Message); }
        }

        void PararSoltar() { soltar.Stop(); pedidoEm = 0; }

        // ---- estado ----

        void GravarEstado()
        {
            try
            {
                Dados.GravarJson("estado.json", new Dictionary<string, object> {
                    { "ligado", Ligado }, { "inicio", inicio }, { "ultimoMovimento", foco != null ? foco.UltimoMovimento() : Foco.Agora() } });
            }
            catch (Exception e) { Trace.WriteLine("[zen] estado: " + e.Message); }
        }

        void MudarEstado(bool ligado)
        {
            Ligado = ligado;
            inicio = ligado ? Foco.Agora() : 0;
            GravarEstado();
            AjustarMinuto();
        }

        // o único timer fixo, 1x por minuto e só com o modo ligado: número da bandeja + retrato do trecho aberto
        void Minuto()
        {
            Retratar();
            Mudou();
        }

        public void Retratar()
        {
            var a = foco.TrechoAberto();
            if (a != null)
            {
                try { Dados.GravarJson("aberto.json", new Dictionary<string, object> { { "inicio", a.inicio }, { "fim", a.fim }, { "app", a.app } }); }
                catch (Exception) { }
            }
            GravarEstado();   // se a luz cair, a volta sabe há quanto tempo o PC estava parado
        }

        void AjustarMinuto()
        {
            if (Ligado) minuto.Start(); else minuto.Stop();
        }

        // o Windows está desligando ou o usuário saiu: grava tudo antes de retornar
        public void Encerrar()
        {
            GravarEstado();
            foco.Fechar();
            foco.Dispose();
            minuto.Stop();
            espera.Stop();
            soltar.Stop();
        }
    }
}
