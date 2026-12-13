// A flor do Zen e as caras dele, desenhadas com a mesma conta de zen@flint.app.br/nucleo/zen-svg.js
// (quadro de 100 × 100, y pra baixo). O autoteste confere ponto a ponto contra o SELO do núcleo.
import AppKit
import Combine
import SwiftUI

enum Flor {
    static let coral = Color(red: 1.0, green: 107.0 / 255.0, blue: 74.0 / 255.0) // #FF6B4A

    /// Os comandos da flor: M/L até A, Q com controle p e fim B. Porta 1:1 de selo() no zen-svg.js.
    struct Segmento {
        let inicio: CGPoint   // A
        let controle: CGPoint // p
        let fim: CGPoint      // B
    }

    static func segmentos(pontas: Int = 8, interno: CGFloat = 0.82, k: CGFloat = 0.5, giro: CGFloat = 0.2) -> [Segmento] {
        let n = pontas * 2
        var v: [CGPoint] = []
        for i in 0..<n {
            let t = CGFloat(i) / CGFloat(n) * .pi * 2 - .pi / 2 + giro
            let r: CGFloat = i % 2 == 1 ? 47 * interno : 47
            v.append(CGPoint(x: 50 + r * cos(t), y: 50 + r * sin(t)))
        }
        return v.indices.map { i in
            let p = v[i], an = v[(i + n - 1) % n], pr = v[(i + 1) % n]
            let a = CGPoint(x: p.x + (an.x - p.x) * k, y: p.y + (an.y - p.y) * k)
            let b = CGPoint(x: p.x + (pr.x - p.x) * k, y: p.y + (pr.y - p.y) * k)
            return Segmento(inicio: a, controle: p, fim: b)
        }
    }

    /// A flor num retângulo qualquer (y pra baixo, como SwiftUI e imagem "flipped").
    static func caminho(em r: CGRect, interno: CGFloat = 0.82) -> CGPath {
        let escala = min(r.width, r.height) / 100
        let ox = r.midX - 50 * escala, oy = r.midY - 50 * escala
        func pt(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * escala, y: oy + p.y * escala) }
        let caminho = CGMutablePath()
        for (i, s) in segmentos(interno: interno).enumerated() {
            if i == 0 { caminho.move(to: pt(s.inicio)) } else { caminho.addLine(to: pt(s.inicio)) }
            caminho.addQuadCurve(to: pt(s.fim), control: pt(s.controle))
        }
        caminho.closeSubpath()
        return caminho
    }

    /// Os números da flor no mesmo formato do SELO do JS, pra comparar no autoteste.
    static func numeros() -> [Double] {
        segmentos().flatMap { s in [s.inicio.x, s.inicio.y, s.controle.x, s.controle.y, s.fim.x, s.fim.y].map { Double($0) } }
    }

    /// Ícone da barra: só preto + transparência (template), 18 × 18 pt, flor de 16 pt.
    /// Desligado = flor vazada; ligado = flor cheia. O macOS pinta de claro/escuro e realça sozinho.
    static func iconeBarra(cheia: Bool) -> NSImage {
        let imagem = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // pétalas mais fundas que as do Zen grande: em 16 pt a flor de 0,82 vira um octógono
            let flor = caminho(em: CGRect(x: 1, y: 1, width: 16, height: 16), interno: 0.68)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.addPath(flor)
            if cheia {
                ctx.fillPath()
            } else {
                // flor de 15 pt de diâmetro + meia linha de cada lado: cabe nos 18 pt sem cortar
                ctx.setLineWidth(1.5)
                ctx.setLineJoin(.round)
                ctx.strokePath()
            }
            return true
        }
        imagem.isTemplate = true
        imagem.accessibilityDescription = cheia ? "Zen, Modo Code ligado" : "Zen"
        return imagem
    }
}

/// As caras do Zen. Mesmas coordenadas de CARAS no zen-svg.js (olhos em y = 48, escala 1,32 em volta de (50, 48)).
enum Cara: String {
    case foco, duvida, triste, dorme, pisca

    static let cy: CGFloat = 48

    /// Desenha os olhos em branco num contexto de 100 × 100 (já escalado por quem chama).
    func desenhar(_ ctx: inout GraphicsContext) {
        let cy = Cara.cy
        let branco = GraphicsContext.Shading.color(.white)
        var g = ctx
        g.translateBy(x: 50, y: cy)
        g.scaleBy(x: 1.32, y: 1.32)
        g.translateBy(x: -50, y: -cy)

        // pílula com o topo cortado: o olhar do Zen
        func corte(_ x: CGFloat, _ c: CGFloat) {
            let w: CGFloat = 10, alt: CGFloat = 19, t = cy - alt / 2, base = cy + alt / 2 - w / 2
            var p = Path()
            p.move(to: CGPoint(x: x - 5, y: t + 3 - c))
            p.addLine(to: CGPoint(x: x + 5, y: t + 3 + c))
            p.addLine(to: CGPoint(x: x + 5, y: base))
            // meia-volta por baixo, de (x+5, base) a (x-5, base): ângulo 0 → 180° passando por 90° (pra baixo)
            p.addRelativeArc(center: CGPoint(x: x, y: base), radius: 5, startAngle: .degrees(0), delta: .degrees(180))
            p.closeSubpath()
            g.fill(p, with: branco)
            g.stroke(p, with: branco, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        func pil(_ x: CGFloat, _ w: CGFloat, _ h: CGFloat, _ dy: CGFloat = 0) {
            let r = CGRect(x: x - w / 2, y: cy - h / 2 + dy, width: w, height: h)
            g.fill(Path(roundedRect: r, cornerRadius: w / 2), with: branco)
        }
        func arco(_ x: CGFloat) {
            var p = Path()
            p.move(to: CGPoint(x: x - 6, y: cy))
            p.addQuadCurve(to: CGPoint(x: x + 6, y: cy), control: CGPoint(x: x, y: cy + 6))
            g.stroke(p, with: branco, style: StrokeStyle(lineWidth: 4.6, lineCap: .round))
        }
        func linha(_ x: CGFloat) {
            g.fill(Path(roundedRect: CGRect(x: x - 7, y: cy - 1.6, width: 14, height: 3.2), cornerRadius: 1.6), with: branco)
        }

        switch self {
        case .foco: corte(40, 1.4); corte(60, -1.4)
        case .duvida: pil(40, 9, 8, 2); pil(60, 9, 19)
        case .triste: corte(40, -3); corte(60, 3)
        case .dorme: arco(39); arco(61)
        case .pisca: linha(40); linha(60)
        }
    }
}

/// O Zen inteiro: flor coral + olhos. Pisca a cada 5 s enquanto estiver na tela (só com o painel aberto).
struct ZenView: View {
    let cara: Cara
    var tamanho: CGFloat = 58
    @State private var piscando = false

    var body: some View {
        Canvas { ctx, size in
            var c = ctx
            let escala = min(size.width, size.height) / 100
            c.scaleBy(x: escala, y: escala)
            c.fill(Path(Flor.caminho(em: CGRect(x: 0, y: 0, width: 100, height: 100))), with: .color(Flor.coral))
            (piscando && cara != .dorme ? Cara.pisca : cara).desenhar(&c)
        }
        .frame(width: tamanho, height: tamanho)
        .accessibilityHidden(true)
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            guard cara != .dorme else { return }
            piscando = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { piscando = false }
        }
    }
}
