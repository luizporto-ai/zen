// O app da bandeja do Zen no Windows: a florzinha perto do relógio e o painel que abre no clique.
// Sem privilégio nenhum: quem escreve no hosts é o serviço, pelo cano.
using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace Zen
{
    public class App : ApplicationContext
    {
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

        readonly Controle controle;
        readonly Painel painel;
        readonly NotifyIcon icone = new NotifyIcon();
        readonly Icon iconeFoco, iconeDorme;
        readonly Ouvinte ouvinte;
        bool encerrado;

        [STAThread]
        public static int Main(string[] args)
        {
            if (args.Length > 0 && args[0] == "--versao") { Console.WriteLine(Versao.TEXTO); return 0; }
            try { SetProcessDPIAware(); } catch (Exception) { }
            bool sozinho;
            using (var unico = new Mutex(true, @"Local\zen-app", out sozinho))
            {
                if (!sozinho) return 0;     // já está aberto: a florzinha já está lá
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.ThreadException += (o, e) => Registrar(e.Exception);
                AppDomain.CurrentDomain.UnhandledException += (o, e) => Registrar(e.ExceptionObject as Exception);
                Application.Run(new App());
            }
            return 0;
        }

        static void Registrar(Exception e)
        {
            try
            {
                Directory.CreateDirectory(Dados.PASTA);
                File.AppendAllText(Path.Combine(Dados.PASTA, "erros.log"), DateTime.Now.ToString("s") + " " + e + Environment.NewLine);
            }
            catch (Exception) { }
        }

        public App()
        {
            // os eventos do sistema (tela travada, suspensão) chegam na thread da interface, não numa à parte
            SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
            controle = new Controle();
            painel = new Painel(controle);
            painel.CreateControl();
            var tam = SystemInformation.SmallIconSize.Width;
            iconeFoco = Flor.Icone("foco", tam);
            iconeDorme = Flor.Icone("dorme", tam);

            var menu = new ContextMenuStrip();
            menu.Items.Add("Abrir o Zen", null, (o, e) => painel.Mostrar());
            menu.Items.Add("Sair", null, (o, e) => Sair());
            icone.ContextMenuStrip = menu;
            icone.MouseUp += (o, e) =>
            {
                if (e.Button != MouseButtons.Left) return;
                // o clique no ícone tira o foco do painel antes de chegar aqui: não reabre o que acabou de fechar
                if (painel.Visible) painel.Esconder();
                else if ((DateTime.Now - painel.escondidoEm).TotalMilliseconds > 350) painel.Mostrar();
            };
            controle.Mudou += AtualizarIcone;
            AtualizarIcone();
            icone.Visible = true;

            ouvinte = new Ouvinte(() => controle.Retratar(), Encerrar);
            Application.ApplicationExit += (o, e) => Encerrar();

            // primeira vez: o Windows esconde ícone novo no "^" e só a pessoa pode trazer pra barra
            var marca = Path.Combine(Dados.PASTA, "ja-abriu");
            if (!File.Exists(marca))
            {
                try { File.WriteAllText(marca, Versao.TEXTO); } catch (Exception) { }
                icone.ShowBalloonTip(15000, "O Zen está aqui",
                    "Se não achar a florzinha, ela está no ^ perto do relógio. Arrasta ela pra barra pra ficar sempre à mão.", ToolTipIcon.None);
            }
            if (controle.aviso != null) icone.ShowBalloonTip(10000, "Zen", controle.aviso, ToolTipIcon.None);
        }

        void AtualizarIcone()
        {
            icone.Icon = controle.Ligado ? iconeFoco : iconeDorme;
            var t = controle.Ligado ? "Zen · " + Stats.Duracao(controle.Segundos()) + " de foco real" : "Zen · Modo Code desligado";
            icone.Text = t.Length > 63 ? t.Substring(0, 63) : t;
        }

        void Encerrar()
        {
            if (encerrado) return;
            encerrado = true;
            try { controle.Encerrar(); } catch (Exception e) { Registrar(e); }
        }

        void Sair()
        {
            Encerrar();
            icone.Visible = false;
            icone.Dispose();
            ExitThread();
        }

        // janela escondida só pra ouvir o Windows desligando: grava antes de responder
        class Ouvinte : NativeWindow
        {
            const int WM_QUERYENDSESSION = 0x11, WM_ENDSESSION = 0x16;
            readonly Action vaiDesligar, aoDesligar;
            // a pergunta pode ser cancelada por outro programa: nela só tira o retrato; o fim de verdade vem no ENDSESSION
            public Ouvinte(Action vaiDesligar, Action aoDesligar)
            {
                this.vaiDesligar = vaiDesligar;
                this.aoDesligar = aoDesligar;
                CreateHandle(new CreateParams { Caption = "zen-ouvinte" });
            }
            protected override void WndProc(ref Message m)
            {
                if (m.Msg == WM_QUERYENDSESSION) { try { vaiDesligar(); } catch (Exception) { } m.Result = (IntPtr)1; return; }
                if (m.Msg == WM_ENDSESSION && m.WParam != IntPtr.Zero) aoDesligar();
                base.WndProc(ref m);
            }
        }
    }

    public static class Versao
    {
        public const string TEXTO = "0.3.0-beta";
    }
}
