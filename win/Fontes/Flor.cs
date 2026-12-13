// A flor do Zen e as caras dele em GDI+, com a mesma conta de nucleo/zen-svg.js (viewBox 100 × 100).
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

namespace Zen
{
    public static class Flor
    {
        public static readonly Color CORAL = Color.FromArgb(0xFF, 0x6B, 0x4A);
        const float CY = 48f;

        // flor de 8 pétalas gordinhas: cantos de uma estrela arredondados por curvas quadráticas
        public static GraphicsPath Selo(float interno = 0.82f)
        {
            int N = 16;
            const float k = 0.5f, giro = 0.2f;
            var v = new PointF[N];
            for (int i = 0; i < N; i++)
            {
                double t = (double)i / N * Math.PI * 2 - Math.PI / 2 + giro;
                double r = i % 2 == 1 ? 47 * interno : 47;
                v[i] = new PointF((float)(50 + r * Math.Cos(t)), (float)(50 + r * Math.Sin(t)));
            }
            var g = new GraphicsPath();
            PointF? ultimo = null;
            for (int i = 0; i < N; i++)
            {
                PointF p = v[i], an = v[(i + N - 1) % N], pr = v[(i + 1) % N];
                var A = new PointF(p.X + (an.X - p.X) * k, p.Y + (an.Y - p.Y) * k);
                var B = new PointF(p.X + (pr.X - p.X) * k, p.Y + (pr.Y - p.Y) * k);
                if (ultimo.HasValue) g.AddLine(ultimo.Value, A);
                // quadrática A-p-B como cúbica
                g.AddBezier(A, new PointF(A.X + 2f / 3 * (p.X - A.X), A.Y + 2f / 3 * (p.Y - A.Y)),
                    new PointF(B.X + 2f / 3 * (p.X - B.X), B.Y + 2f / 3 * (p.Y - B.Y)), B);
                ultimo = B;
            }
            g.CloseFigure();
            return g;
        }

        // pílula com o topo cortado: o olhar do Zen
        static GraphicsPath Corte(float x, float c)
        {
            const float alt = 19f;
            float t = CY - alt / 2, baixo = CY + alt / 2 - 5;
            var g = new GraphicsPath();
            g.AddLine(x - 5, t + 3 - c, x + 5, t + 3 + c);
            g.AddLine(x + 5, t + 3 + c, x + 5, baixo);
            g.AddArc(x - 5, baixo - 5, 10, 10, 0, 180);
            g.CloseFigure();
            return g;
        }

        static GraphicsPath Pilula(float x, float w, float h, float dy)
        {
            float y = CY - h / 2 + dy, r = w / 2;
            var g = new GraphicsPath();
            if (h <= w) { g.AddEllipse(x - w / 2, y, w, h); return g; }
            g.AddArc(x - r, y, w, w, 180, 180);
            g.AddLine(x + r, y + r, x + r, y + h - r);
            g.AddArc(x - r, y + h - w, w, w, 0, 180);
            g.CloseFigure();
            return g;
        }

        static void Caras(Graphics g, string cara)
        {
            var antes = g.Transform;
            g.TranslateTransform(50, CY);
            g.ScaleTransform(1.32f, 1.32f);
            g.TranslateTransform(-50, -CY);
            using (var b = new SolidBrush(Color.White))
            using (var p = new Pen(Color.White, 2) { LineJoin = LineJoin.Round })
            {
                var formas = new List<GraphicsPath>();
                if (cara == "duvida") { formas.Add(Pilula(40, 9, 8, 2)); formas.Add(Pilula(60, 9, 19, 0)); }
                else if (cara == "triste") { formas.Add(Corte(40, -3)); formas.Add(Corte(60, 3)); }
                else if (cara == "dorme")
                {
                    using (var arco = new Pen(Color.White, 4.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                        foreach (var x in new[] { 39f, 61f })
                            g.DrawBezier(arco, x - 6, CY, x - 2, CY + 4, x + 2, CY + 4, x + 6, CY);
                }
                else if (cara == "pisca")
                {
                    foreach (var x in new[] { 40f, 60f })
                        using (var l = Pilula(x, 3.2f, 14, 0)) { var m = new Matrix(); m.RotateAt(90, new PointF(x, CY)); l.Transform(m); g.FillPath(b, l); }
                }
                else { formas.Add(Corte(40, 1.4f)); formas.Add(Corte(60, -1.4f)); }
                foreach (var f in formas) { g.FillPath(b, f); if (cara != "duvida") g.DrawPath(p, f); f.Dispose(); }
            }
            g.Transform = antes;
        }

        // desenha o Zen dentro de (x, y, lado, lado)
        public static void Desenhar(Graphics g, string cara, float x, float y, float lado, Color? cor = null, float interno = 0.82f)
        {
            var antes = g.Transform;
            var suave = g.SmoothingMode;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TranslateTransform(x, y);
            g.ScaleTransform(lado / 100f, lado / 100f);
            using (var s = Selo(interno))
            using (var b = new SolidBrush(cor ?? CORAL)) g.FillPath(b, s);
            Caras(g, cara);
            g.Transform = antes;
            g.SmoothingMode = suave;
        }

        public static Bitmap Imagem(string cara, int lado, float interno = 0.82f)
        {
            var bmp = new Bitmap(lado, lado, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.Transparent);
                Desenhar(g, cara, 0, 0, lado, null, interno);
            }
            return bmp;
        }

        [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

        // ícone da bandeja: pétalas mais fundas, senão em 16 px a flor vira um octógono
        public static Icon Icone(string cara, int lado)
        {
            using (var bmp = Imagem(cara, lado, lado <= 24 ? 0.72f : 0.82f))
            {
                var h = bmp.GetHicon();
                var ic = (Icon)Icon.FromHandle(h).Clone();
                DestroyIcon(h);
                return ic;
            }
        }
    }
}
