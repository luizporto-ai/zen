// O painel que abre perto do relógio: o Zen falando, o botão Modo Code, o atrito pra desligar e as abas
// Foco / Stats / Bloqueios. Desenhado à mão (GDI+) pra ficar igual ao do Linux e do Mac: fundo #0d0d0e,
// superfícies #141416 e #1b1b1d, coral #FF6B4A.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Zen
{
    public class Painel : Form
    {
        static readonly Color FUNDO = Color.FromArgb(0x0d, 0x0d, 0x0e), S1 = Color.FromArgb(0x14, 0x14, 0x16),
            S2 = Color.FromArgb(0x1b, 0x1b, 0x1d), S3 = Color.FromArgb(0x23, 0x23, 0x26), CINZA = Color.FromArgb(0x88, 0x88, 0x88),
            APAGADO = Color.FromArgb(0x66, 0x66, 0x66), FALA = Color.FromArgb(0xe8, 0xe8, 0xe8), BORDA = Color.FromArgb(0x2a, 0x2a, 0x2d),
            CORAL_CLARO = Color.FromArgb(0xff, 0x7d, 0x5f), TINTA_CORAL = Color.FromArgb(0x1a, 0x0a, 0x05);
        static readonly Dictionary<string, string> SUB = new Dictionary<string, string> {
            { "foco", "protegendo seu foco" }, { "duvida", "desconfiado" }, { "triste", "esperando você pensar" }, { "dorme", "dormindo" } };

        readonly Controle c;
        readonly TextBox entrada = new TextBox();
        readonly Timer pisca = new Timer { Interval = 5000 };
        readonly Timer piscaVolta = new Timer { Interval = 160 };
        bool piscando;
        float E = 1f;               // escala do DPI
        const int LARGURA = 330;
        Font fTexto, fPequeno, fNegrito, fNome, fNumero, fRotulo;
        readonly List<KeyValuePair<Rectangle, Action>> zonas = new List<KeyValuePair<Rectangle, Action>>();
        Point mouse = new Point(-1, -1);
        int rolagem;                // linhas roladas na lista de sites
        Rectangle zonaLista;
        int linhasLista;
        Rectangle zonaEntrada = Rectangle.Empty;
        string erroEntrada;
        public DateTime escondidoEm = DateTime.MinValue;

        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int tam);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);

        public Painel(Controle controle)
        {
            c = controle;
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            TopMost = true;
            BackColor = FUNDO;
            DoubleBuffered = true;
            KeyPreview = true;
            Text = "Zen";
            AutoScaleMode = AutoScaleMode.None;
            using (var g = CreateGraphics()) E = g.DpiX / 96f;
            CriarFontes();

            entrada.BorderStyle = BorderStyle.None;
            entrada.BackColor = S1;
            entrada.ForeColor = Color.White;
            entrada.Font = fTexto;
            entrada.Visible = false;
            entrada.KeyDown += (o, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                erroEntrada = c.AdicionarSite(entrada.Text);
                if (erroEntrada == null) entrada.Text = "";
                Remontar();
            };
            Controls.Add(entrada);
            HandleCreated += (o, e) => SendMessage(entrada.Handle, 0x1501, (IntPtr)1, "adicionar site (ex.: x.com)");

            pisca.Tick += (o, e) => { piscando = true; piscaVolta.Start(); Invalidate(); };
            piscaVolta.Tick += (o, e) => { piscaVolta.Stop(); piscando = false; Invalidate(); };
            Deactivate += (o, e) => Esconder();
            KeyDown += (o, e) => { if (e.KeyCode == Keys.Escape) Esconder(); };
            c.Mudou += () => { if (Visible) Remontar(); };
        }

        void CriarFontes()
        {
            fTexto = new Font("Segoe UI", 9.75f);
            fPequeno = new Font("Segoe UI", 8.5f);
            fRotulo = new Font("Segoe UI", 8.25f);
            fNegrito = new Font("Segoe UI Semibold", 9.75f);
            fNome = new Font("Segoe UI", 13f, FontStyle.Bold);
            fNumero = new Font("Segoe UI", 15f, FontStyle.Bold);
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;          // CS_DROPSHADOW
                cp.ExStyle |= 0x80;                // WS_EX_TOOLWINDOW: fora do Alt+Tab
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            int redondo = 2;                       // Windows 11: cantos arredondados do próprio sistema
            try { DwmSetWindowAttribute(Handle, 33, ref redondo, 4); } catch (Exception) { }
        }

        int S(float x) { return (int)Math.Round(x * E); }

        public void Mostrar()
        {
            c.tela = Controle.Tela.Principal;
            erroEntrada = null;
            rolagem = 0;
            Remontar();
            Posicionar();
            Show();
            Activate();
            pisca.Start();
        }

        public void Esconder()
        {
            if (!Visible) return;
            escondidoEm = DateTime.Now;
            pisca.Stop();
            Hide();
            c.aviso = null;   // o aviso é dito uma vez, como no Linux
            // fechou no meio da espera: conta como "desisti" (o pedido de desligar sai do hosts)
            if (c.tela != Controle.Tela.Principal) c.Desistir();
        }

        // perto do relógio: no canto da área de trabalho do lado da barra de tarefas
        void Posicionar()
        {
            var cur = Cursor.Position;
            var tela = Screen.FromPoint(cur);
            Rectangle wa = tela.WorkingArea, b = tela.Bounds;
            int m = S(10);
            int x = Math.Max(wa.Left + m, Math.Min(cur.X - Width / 2, wa.Right - Width - m));
            int y = wa.Bottom - Height - m;
            if (wa.Top > b.Top) y = wa.Top + m;
            else if (wa.Left > b.Left) { x = wa.Left + m; y = Math.Max(wa.Top + m, Math.Min(cur.Y - Height / 2, wa.Bottom - Height - m)); }
            else if (wa.Right < b.Right) { x = wa.Right - Width - m; y = Math.Max(wa.Top + m, Math.Min(cur.Y - Height / 2, wa.Bottom - Height - m)); }
            Location = new Point(x, y);
        }

        void Remontar()
        {
            int antesBase = Bottom;
            bool ancorarEmbaixo = Visible && Top > Screen.FromControl(this).WorkingArea.Top + S(20);
            using (var g = CreateGraphics()) { int h = Montar(g, false); Size = new Size(S(LARGURA), h); }
            if (ancorarEmbaixo) Top = antesBase - Height;
            PosicionarEntrada();
            Invalidate();
        }

        void PosicionarEntrada()
        {
            bool mostrar = c.tela == Controle.Tela.Principal && c.aba == "bloqueios" && zonaEntrada != Rectangle.Empty;
            entrada.Visible = mostrar;
            if (!mostrar) return;
            int alt = entrada.PreferredHeight;
            entrada.SetBounds(zonaEntrada.Left + S(12), zonaEntrada.Top + (zonaEntrada.Height - alt) / 2, zonaEntrada.Width - S(24), alt);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            Montar(e.Graphics, true);
        }

        // retrato pro autoteste: desenha a tela atual num bitmap, sem janela
        public Bitmap Retrato()
        {
            int h;
            using (var bmp0 = new Bitmap(1, 1)) using (var g0 = Graphics.FromImage(bmp0)) h = Montar(g0, false);
            var bmp = new Bitmap(S(LARGURA), h);
            using (var g = Graphics.FromImage(bmp))
            {
                g.Clear(FUNDO);
                g.SmoothingMode = SmoothingMode.AntiAlias;
                Montar(g, true);
                if (zonaEntrada != Rectangle.Empty && c.tela == Controle.Tela.Principal && c.aba == "bloqueios")
                    Texto(g, "adicionar site (ex.: x.com)", fTexto, APAGADO, S1, new Rectangle(zonaEntrada.Left + S(12), zonaEntrada.Top, zonaEntrada.Width - S(24), zonaEntrada.Height), TextFormatFlags.VerticalCenter);
            }
            return bmp;
        }

        // ---- desenho ----

        static GraphicsPath Redondo(Rectangle r, int raio)
        {
            int d = Math.Min(raio * 2, Math.Min(r.Width, r.Height));
            var p = new GraphicsPath();
            if (d <= 0) { p.AddRectangle(r); return p; }
            p.AddArc(r.Left, r.Top, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Top, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.Left, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        static void Caixa(Graphics g, Rectangle r, int raio, Color cor)
        {
            using (var p = Redondo(r, raio)) using (var b = new SolidBrush(cor)) g.FillPath(b, p);
        }

        static void Texto(Graphics g, string t, Font f, Color cor, Color fundo, Rectangle r, TextFormatFlags extra)
        {
            TextRenderer.DrawText(g, t, f, r, cor, fundo, TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | extra);
        }

        int AlturaTexto(Graphics g, string t, Font f, int largura)
        {
            return TextRenderer.MeasureText(g, t, f, new Size(largura, int.MaxValue),
                TextFormatFlags.WordBreak | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix).Height;
        }

        bool Sobre(Rectangle r) { return r.Contains(mouse); }

        void Zona(Rectangle r, Action a) { zonas.Add(new KeyValuePair<Rectangle, Action>(r, a)); }

        string Cara()
        {
            if (c.tela == Controle.Tela.Pergunta) return "duvida";
            if (c.tela == Controle.Tela.Certeza) return "triste";
            return c.Ligado ? "foco" : "dorme";
        }

        string Fala()
        {
            if (c.tela == Controle.Tela.Pergunta) return "Desligar agora vai te ajudar? Ou é a vontade de abrir o Instagram falando?";
            if (c.tela == Controle.Tela.Certeza) return string.Format("Tem certeza? Respira {0} segundos comigo. Se ainda quiser depois, eu libero.", Controle.ESPERA_SEG);
            if (c.aviso != null) return c.aviso;
            if (!c.Ligado) return "Bora focar? Liga o Modo Code e eu tranco as distrações.";
            return Stats.Duracao(c.Segundos()) + " de foco real. Instagram, TikTok e YouTube estão trancados. Segue o jogo.";
        }

        // percorre a tela inteira; pintar=false só mede a altura e marca as zonas de clique
        int Montar(Graphics g, bool pintar)
        {
            zonas.Clear();
            zonaEntrada = Rectangle.Empty;
            int m = S(16), w = S(LARGURA) - 2 * m, y = m;

            // cabeça
            string cara = Cara();
            if (pintar)
            {
                Flor.Desenhar(g, piscando && cara != "dorme" ? "pisca" : cara, m, y, S(56));
                Texto(g, "Zen", fNome, Color.White, FUNDO, new Rectangle(m + S(68), y + S(8), w, S(24)), TextFormatFlags.Left);
                Texto(g, SUB[cara], fPequeno, CINZA, FUNDO, new Rectangle(m + S(68), y + S(32), w, S(18)), TextFormatFlags.Left);
            }
            y += S(56) + S(12);

            // fala
            string fala = Fala();
            int pad = S(12), hFala = AlturaTexto(g, fala, fTexto, w - 2 * pad) + 2 * S(10);
            if (pintar)
            {
                var r = new Rectangle(m, y, w, hFala);
                using (var p = new GraphicsPath())
                {
                    int d = S(36), d2 = S(12);
                    p.AddArc(r.Left, r.Top, d, d, 180, 90);
                    p.AddArc(r.Right - d, r.Top, d, d, 270, 90);
                    p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
                    p.AddArc(r.Left, r.Bottom - d2, d2, d2, 90, 90);
                    p.CloseFigure();
                    using (var b = new SolidBrush(S1)) g.FillPath(b, p);
                }
                Texto(g, fala, fTexto, FALA, S1, new Rectangle(m + pad, y + S(10), w - 2 * pad, hFala), TextFormatFlags.WordBreak);
            }
            y += hFala + S(12);

            if (c.tela == Controle.Tela.Pergunta)
            {
                y = Dois(g, pintar, y, m, w, "Vai sim", true, false, () => c.IrPara(Controle.Tela.Certeza),
                    "Volto pro foco", () => c.Desistir());
            }
            else if (c.tela == Controle.Tela.Certeza)
            {
                bool pronto = c.restante <= 0;
                string rotulo = pronto ? "Desligar" : string.Format("Desligar em {0}:{1:00}", c.restante / 60, c.restante % 60);
                y = Dois(g, pintar, y, m, w, rotulo, true, !pronto, () => c.Desligar(), "Desisti, volto", () => c.Desistir());
            }
            else
            {
                y = BotaoModo(g, pintar, y, m, w);
                y = Abas(g, pintar, y, m, w, new[] { "foco", "stats", "bloqueios" }, new[] { "Foco", "Stats", "Bloqueios" }, c.aba,
                    id => { c.aba = id; c.aviso = null; erroEntrada = null; rolagem = 0; Remontar(); });
                y += S(12);
                if (c.aba == "stats") y = Estatisticas(g, pintar, y, m, w);
                else if (c.aba == "bloqueios") y = Bloqueios(g, pintar, y, m, w);
                else
                {
                    var t = c.Historico();
                    long agora = Foco.Agora();
                    y = Cartoes(g, pintar, y, m, w, Stats.Duracao(Stats.Resumir(t, "dia", agora).total), "foco real hoje",
                        Stats.DiasSeguidos(t, agora).ToString(), "dias seguidos com foco");
                }
            }
            if (pintar)
                using (var p = new Pen(Color.FromArgb(18, 255, 255, 255))) g.DrawRectangle(p, 0, 0, S(LARGURA) - 1, y + m - 1);
            return y + m;
        }

        int Dois(Graphics g, bool pintar, int y, int m, int w, string a, bool aFantasma, bool aApagado, Action fa, string b, Action fb)
        {
            int esp = S(8), lw = (w - esp) / 2, h = S(44);
            var ra = new Rectangle(m, y, lw, h);
            var rb = new Rectangle(m + lw + esp, y, w - lw - esp, h);
            if (pintar)
            {
                Color fundoA = Sobre(ra) && !aApagado ? S3 : S2;
                Caixa(g, ra, S(16), fundoA);
                Texto(g, a, fNegrito, aApagado ? APAGADO : Color.White, fundoA, ra, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                Color fundoB = Sobre(rb) ? Color.FromArgb(0xe8, 0xe8, 0xe8) : Color.White;
                Caixa(g, rb, S(16), fundoB);
                Texto(g, b, fNegrito, Color.FromArgb(0x0a, 0x0a, 0x0a), fundoB, rb, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
            }
            Zona(ra, fa);
            Zona(rb, fb);
            return y + h;
        }

        int BotaoModo(Graphics g, bool pintar, int y, int m, int w)
        {
            var r = new Rectangle(m, y, w, S(50));
            bool on = c.Ligado;
            if (pintar)
            {
                Color fundo = on ? (Sobre(r) ? CORAL_CLARO : Flor.CORAL) : (Sobre(r) ? S3 : S2);
                Caixa(g, r, S(18), fundo);
                Texto(g, "Modo Code", fNegrito, on ? TINTA_CORAL : Color.White, fundo, new Rectangle(r.Left + S(16), r.Top, w, r.Height), TextFormatFlags.VerticalCenter);
                var sw = new Rectangle(r.Right - S(16) - S(42), r.Top + (r.Height - S(24)) / 2, S(42), S(24));
                Caixa(g, sw, S(12), on ? Color.FromArgb(64, 0, 0, 0) : Color.FromArgb(0x3a, 0x3a, 0x3c));
                int bola = S(18), bx = on ? sw.Right - S(3) - bola : sw.Left + S(3);
                using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, bx, sw.Top + S(3), bola, bola);
            }
            Zona(r, () => { if (on) c.IrPara(Controle.Tela.Pergunta); else c.Ligar(); });
            return y + S(50) + S(12);
        }

        int Abas(Graphics g, bool pintar, int y, int m, int w, string[] ids, string[] nomes, string atual, Action<string> fn)
        {
            var r = new Rectangle(m, y, w, S(34));
            if (pintar) Caixa(g, r, S(14), S1);
            int n = ids.Length, esp = S(4), lw = (w - 2 * S(3) - (n - 1) * esp) / n;
            for (int i = 0; i < n; i++)
            {
                var ra = new Rectangle(r.Left + S(3) + i * (lw + esp), r.Top + S(3), lw, r.Height - 2 * S(3));
                bool ativa = ids[i] == atual;
                if (pintar)
                {
                    if (ativa) Caixa(g, ra, S(11), S2);
                    Texto(g, nomes[i], ativa ? fNegrito : fPequeno, ativa || Sobre(ra) ? Color.White : CINZA, ativa ? S2 : S1, ra,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                }
                string id = ids[i];
                Zona(ra, () => fn(id));
            }
            return y + S(34);
        }

        int Cartoes(Graphics g, bool pintar, int y, int m, int w, string n1, string r1, string n2, string r2)
        {
            int esp = S(8), lw = (w - esp) / 2, h = S(64);
            var pares = new[] { new { n = n1, r = r1, x = m, l = lw }, new { n = n2, r = r2, x = m + lw + esp, l = w - lw - esp } };
            if (pintar)
                foreach (var p in pares)
                {
                    var rc = new Rectangle(p.x, y, p.l, h);
                    Caixa(g, rc, S(16), S1);
                    Texto(g, p.n, fNumero, Color.White, S1, new Rectangle(p.x + S(12), y + S(9), p.l - S(16), S(30)), TextFormatFlags.Left);
                    Texto(g, p.r, fRotulo, CINZA, S1, new Rectangle(p.x + S(12), y + S(40), p.l - S(16), S(18)), TextFormatFlags.Left | TextFormatFlags.EndEllipsis);
                }
            return y + h;
        }

        int Estatisticas(Graphics g, bool pintar, int y, int m, int w)
        {
            y = Abas(g, pintar, y, m, w, new[] { "dia", "semana", "mes" }, new[] { "Hoje", "Semana", "Mês" }, c.periodo,
                id => { c.periodo = id; Remontar(); });
            y += S(10);
            var r = Stats.Resumir(c.Historico(), c.periodo, Foco.Agora());
            string nome = c.periodo == "dia" ? "hoje" : c.periodo == "semana" ? "na semana" : "no mês";
            string contra = c.periodo == "dia" ? "vs ontem até agora" : c.periodo == "semana" ? "vs semana passada" : "vs mês passado";
            string variacao = r.variacao == null ? "novo" : (r.variacao > 0 ? "+" : "") + r.variacao + "%";
            y = Cartoes(g, pintar, y, m, w, Stats.Duracao(r.total), "foco real " + nome, variacao, contra);
            y += S(10);

            // barras
            int alturaMax = S(72), n = r.barras.Count, esp = S(4), bw = (w - (n - 1) * esp) / Math.Max(1, n);
            long max = Math.Max(1, r.barras.Max(b => b.seg));
            int maior = r.barras.FindIndex(b => b.seg > 0 && b.seg == max);
            if (pintar)
                for (int i = 0; i < n; i++)
                {
                    int h = Math.Max(S(4), (int)Math.Round((double)r.barras[i].seg / max * alturaMax));
                    var rb = new Rectangle(m + i * (bw + esp), y + alturaMax - h, bw, h);
                    Caixa(g, rb, Math.Min(S(5), bw / 2), i == maior ? Flor.CORAL : S2);
                    string rot = n <= 7 || i % 6 == 0 ? r.barras[i].rotulo : "";
                    if (rot != "")
                        Texto(g, rot, fRotulo, APAGADO, FUNDO, new Rectangle(m + i * (bw + esp) - S(10), y + alturaMax + S(4), bw + S(20), S(16)), TextFormatFlags.HorizontalCenter);
                }
            y += alturaMax + S(24);

            // apps
            if (r.apps.Count == 0)
            {
                if (pintar) Texto(g, "Nada contado ainda nesse período.", fPequeno, CINZA, FUNDO, new Rectangle(m, y, w, S(20)), TextFormatFlags.Left);
                return y + S(20);
            }
            foreach (var a in r.apps.Take(5))
            {
                if (pintar)
                {
                    Texto(g, a.app, fPequeno, Color.FromArgb(0xcc, 0xcc, 0xcc), FUNDO, new Rectangle(m + S(2), y, w - S(80), S(28)), TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
                    Texto(g, Stats.Duracao(a.seg), fNegrito, Color.White, FUNDO, new Rectangle(m, y, w - S(2), S(28)), TextFormatFlags.VerticalCenter | TextFormatFlags.Right);
                    using (var p = new Pen(S2)) g.DrawLine(p, m, y + S(28), m + w, y + S(28));
                }
                y += S(29);
            }
            return y;
        }

        int Bloqueios(Graphics g, bool pintar, int y, int m, int w)
        {
            const int VISIVEIS = 6;
            var sites = c.config.sites;
            linhasLista = sites.Count;
            rolagem = Math.Max(0, Math.Min(rolagem, sites.Count - VISIVEIS));
            int lh = S(30), mostra = Math.Min(VISIVEIS, sites.Count);
            zonaLista = new Rectangle(m, y, w, mostra * lh);
            for (int i = 0; i < mostra; i++)
            {
                string site = sites[i + rolagem];
                var rl = new Rectangle(m, y + i * lh, w, lh);
                var rx = new Rectangle(rl.Right - S(30), rl.Top, S(30), lh);
                if (pintar)
                {
                    Texto(g, site, fTexto, Color.White, FUNDO, new Rectangle(rl.Left + S(4), rl.Top, w - S(40), lh), TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
                    if (!c.Ligado) Texto(g, "×", fNome, Sobre(rx) ? Flor.CORAL : CINZA, FUNDO, rx, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                    using (var p = new Pen(S2)) g.DrawLine(p, m, rl.Bottom - 1, m + w, rl.Bottom - 1);
                }
                // com o modo ligado não dá pra tirar site: seria um jeito de pular o atrito
                if (!c.Ligado) Zona(rx, () => c.TirarSite(site));
            }
            y += mostra * lh;
            if (sites.Count > VISIVEIS)
            {
                if (pintar) Texto(g, string.Format("{0}–{1} de {2} · role pra ver mais", rolagem + 1, rolagem + mostra, sites.Count), fRotulo, APAGADO, FUNDO,
                    new Rectangle(m, y + S(4), w, S(16)), TextFormatFlags.Left);
                y += S(20);
            }
            y += S(8);
            zonaEntrada = new Rectangle(m, y, w, S(38));
            if (pintar)
            {
                Caixa(g, zonaEntrada, S(14), S1);
                using (var path = Redondo(zonaEntrada, S(14)))
                using (var p = new Pen(entrada.Focused ? Flor.CORAL : BORDA)) g.DrawPath(p, path);
            }
            Zona(zonaEntrada, () => entrada.Focus());
            y += S(38);
            string dica = erroEntrada ?? (c.Ligado ? "Pra tirar um site, desliga o Modo Code antes." : null);
            if (dica != null)
            {
                int h = AlturaTexto(g, dica, fRotulo, w);
                if (pintar) Texto(g, dica, fRotulo, erroEntrada != null ? Flor.CORAL : CINZA, FUNDO, new Rectangle(m, y + S(6), w, h), TextFormatFlags.WordBreak);
                y += h + S(6);
            }
            return y;
        }

        // ---- mouse ----

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            bool antes = zonas.Any(z => z.Key.Contains(mouse)), depois = zonas.Any(z => z.Key.Contains(e.Location));
            var velha = zonas.FirstOrDefault(z => z.Key.Contains(mouse)).Key;
            mouse = e.Location;
            var nova = zonas.FirstOrDefault(z => z.Key.Contains(mouse)).Key;
            Cursor = depois ? Cursors.Hand : Cursors.Default;
            if (antes != depois || velha != nova) Invalidate();
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            base.OnMouseLeave(e);
            mouse = new Point(-1, -1);
            Invalidate();
        }

        protected override void OnMouseClick(MouseEventArgs e)
        {
            base.OnMouseClick(e);
            if (e.Button != MouseButtons.Left) return;
            var z = zonas.FirstOrDefault(x => x.Key.Contains(e.Location));
            if (z.Value != null) z.Value();
        }

        protected override void OnMouseWheel(MouseEventArgs e)
        {
            base.OnMouseWheel(e);
            if (c.aba != "bloqueios" || !zonaLista.Contains(e.Location)) return;
            rolagem = Math.Max(0, Math.Min(rolagem + (e.Delta > 0 ? -1 : 1), linhasLista - 6));
            Invalidate();
        }
    }
}
