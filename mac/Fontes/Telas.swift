// As telas do painel, com a mesma copy e o mesmo fluxo do menu.js do GNOME:
// Zen falando, botão Modo Code, atrito pra desligar (pergunta + 60 s) e abas Foco / Stats / Bloqueios.
// Segue o claro/escuro do sistema; no escuro usa a paleta do GNOME. Coral é o destaque nos dois.
import AppKit
import SwiftUI

struct Paleta {
    let fundo: Color, superficie: Color, superficie2: Color, texto: Color, apagado: Color, linha: Color

    static func para(_ esquema: ColorScheme) -> Paleta {
        esquema == .dark
            ? Paleta(fundo: Color(red: 13 / 255, green: 13 / 255, blue: 14 / 255).opacity(0.92),
                     superficie: Color(red: 20 / 255, green: 20 / 255, blue: 22 / 255),
                     superficie2: Color(red: 27 / 255, green: 27 / 255, blue: 29 / 255),
                     texto: .white, apagado: Color(white: 0.53), linha: Color(red: 27 / 255, green: 27 / 255, blue: 29 / 255))
            : Paleta(fundo: .clear,
                     superficie: Color.primary.opacity(0.05),
                     superficie2: Color.primary.opacity(0.09),
                     texto: .primary, apagado: .secondary, linha: Color.primary.opacity(0.08))
    }
}

enum Fonte {
    static let corpo = Font.system(size: 13)
    static let legenda = Font.system(size: 11)
    static let nome = Font.system(size: 18, weight: .heavy, design: .rounded)
    static let numero = Font.system(size: 22, weight: .heavy, design: .rounded)
}

/// Balão de fala: cantos de 18 pt, o de baixo à esquerda de 6 (aponta pro Zen).
struct Balao: Shape {
    func path(in r: CGRect) -> Path {
        let g: CGFloat = 18, p: CGFloat = 6
        var c = Path()
        c.move(to: CGPoint(x: r.minX + g, y: r.minY))
        c.addLine(to: CGPoint(x: r.maxX - g, y: r.minY))
        c.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + g), control: CGPoint(x: r.maxX, y: r.minY))
        c.addLine(to: CGPoint(x: r.maxX, y: r.maxY - g))
        c.addQuadCurve(to: CGPoint(x: r.maxX - g, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        c.addLine(to: CGPoint(x: r.minX + p, y: r.maxY))
        c.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - p), control: CGPoint(x: r.minX, y: r.maxY))
        c.addLine(to: CGPoint(x: r.minX, y: r.minY + g))
        c.addQuadCurve(to: CGPoint(x: r.minX + g, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        c.closeSubpath()
        return c
    }
}

func relogio(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

struct PainelView: View {
    @ObservedObject var c: Controle
    var aoSair: () -> Void = { NSApp.terminate(nil) }
    @Environment(\.colorScheme) private var esquema
    @State private var entrada = ""

    private var p: Paleta { Paleta.para(esquema) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cabeca
            Text(c.fala)
                .font(.system(size: 13.5))
                .foregroundColor(p.texto.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 13).padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Balao().fill(p.superficie))
            switch c.tela {
            case .pergunta:
                dois(botao("Vai sim", estilo: .fantasma) { c.irPara(.certeza) },
                     botao("Volto pro foco", estilo: .cheio) { c.irPara(.principal) })
            case .certeza:
                dois(botao(c.restante > 0 ? "Desligar em \(relogio(c.restante))" : "Desligar",
                           estilo: c.restante > 0 ? .apagado : .fantasma) { c.desligarModo() },
                     botao("Desisti, volto", estilo: .cheio) { c.irPara(.principal) })
            case .principal:
                botaoModo
                segmentado([("foco", "Foco"), ("stats", "Stats"), ("bloqueios", "Bloqueios")], atual: c.aba.rawValue) {
                    c.aba = Controle.Aba(rawValue: $0) ?? .foco
                }
                conteudoAba
            }
            HStack {
                Spacer()
                Button("Sair do Zen", action: aoSair)
                    .buttonStyle(.plain)
                    .font(Fonte.legenda)
                    .foregroundColor(p.apagado)
                    .keyboardShortcut("q", modifiers: .command)
            }
        }
        .padding(16)
        .frame(width: larguraPainel, alignment: .topLeading)
        .background(p.fundo)
        .foregroundColor(p.texto)
    }

    private var cabeca: some View {
        HStack(spacing: 12) {
            ZenView(cara: c.cara, tamanho: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text("Zen").font(Fonte.nome)
                Text(c.subtitulo).font(.system(size: 12)).foregroundColor(p.apagado)
            }
        }
    }

    private var botaoModo: some View {
        Button(action: { c.alternar() }) {
            HStack {
                Text("Modo Code").font(.system(size: 14, weight: .semibold))
                Spacer()
                ZStack(alignment: c.ligado ? .trailing : .leading) {
                    Capsule().fill(c.ligado ? Color.black.opacity(0.25) : (esquema == .dark ? Color(white: 0.23) : Color.black.opacity(0.2)))
                        .frame(width: 42, height: 24)
                    Circle().fill(Color.white).frame(width: 18, height: 18).padding(3)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 13)
            .foregroundColor(c.ligado ? Color(red: 26 / 255, green: 10 / 255, blue: 5 / 255) : p.texto)
            .background(RoundedRectangle(cornerRadius: 18).fill(c.ligado ? Flor.coral : p.superficie2))
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .opacity(c.ocupado ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(c.ocupado)
        .accessibilityLabel(c.ligado ? "Modo Code ligado. Desligar" : "Modo Code desligado. Ligar")
    }

    @ViewBuilder private var conteudoAba: some View {
        let _ = c.tique // relê os números a cada minuto e a cada abertura
        switch c.aba {
        case .foco:
            cartoes([(c.duracao(c.resumo("dia")?.total ?? 0), "foco real hoje"), ("\(c.diasSeguidos())", "dias seguidos com foco")])
        case .stats:
            stats
        case .bloqueios:
            bloqueios
        }
    }

    private var stats: some View {
        let r = c.resumo(c.periodo)
        let nome = ["dia": "hoje", "semana": "na semana", "mes": "no mês"][c.periodo] ?? ""
        let contra = ["dia": "vs ontem até agora", "semana": "vs semana passada", "mes": "vs mês passado"][c.periodo] ?? ""
        let variacao = r?.variacao.map { "\($0 > 0 ? "+" : "")\($0)%" } ?? "novo"
        return VStack(alignment: .leading, spacing: 10) {
            segmentado([("dia", "Hoje"), ("semana", "Semana"), ("mes", "Mês")], atual: c.periodo) { c.periodo = $0 }
            cartoes([(c.duracao(r?.total ?? 0), "foco real \(nome)"), (variacao, contra)])
            barras(r?.barras ?? [])
            VStack(spacing: 0) {
                let apps = Array((r?.apps ?? []).prefix(5))
                if apps.isEmpty {
                    Text("Nada contado ainda nesse período.").font(.system(size: 12)).foregroundColor(p.apagado)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(apps, id: \.app) { a in
                    HStack {
                        Text(a.app).font(.system(size: 12.5)).foregroundColor(p.texto.opacity(0.8)).lineLimit(1)
                        Spacer()
                        Text(c.duracao(a.seg)).font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.vertical, 6).padding(.horizontal, 2)
                    .overlay(Rectangle().fill(p.linha).frame(height: 1), alignment: .bottom)
                }
            }
        }
    }

    private func barras(_ lista: [Barra]) -> some View {
        let altura: CGFloat = 72
        let maximo = max(1, lista.map(\.seg).max() ?? 1)
        let maior = lista.firstIndex { $0.seg > 0 && $0.seg == maximo }
        return HStack(alignment: .bottom, spacing: lista.count > 7 ? 2 : 4) {
            ForEach(Array(lista.enumerated()), id: \.offset) { item in
                let i = item.offset, b = item.element
                VStack(spacing: 4) {
                    UnevenTopo()
                        .fill(i == maior ? Flor.coral : p.superficie2)
                        .frame(height: max(4, (CGFloat(b.seg) / CGFloat(maximo) * altura).rounded()))
                    Text(lista.count <= 7 || i % 6 == 0 ? b.rotulo : " ")
                        .font(.system(size: 10)).foregroundColor(p.apagado).lineLimit(1).fixedSize()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 96, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gráfico do foco por \(lista.count <= 7 ? "dia" : "período")")
    }

    private var bloqueios: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(c.sites, id: \.self) { site in
                        HStack {
                            Text(site).font(.system(size: 13))
                            Spacer()
                            if !c.ligado {
                                Button(action: { c.removerSite(site) }) {
                                    Text("×").font(.system(size: 15)).foregroundColor(p.apagado).padding(.horizontal, 8)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Tirar \(site) da lista")
                            }
                        }
                        .frame(height: 30)
                        .padding(.horizontal, 4)
                        .overlay(Rectangle().fill(p.linha).frame(height: 1), alignment: .bottom)
                    }
                }
            }
            .frame(height: min(CGFloat(c.sites.count) * 30, 180))
            TextField("adicionar site (ex.: x.com)", text: $entrada)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 14).fill(p.superficie))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.linha, lineWidth: 1))
                .padding(.top, 8)
                .onSubmit {
                    let texto = entrada
                    c.adicionarSite(texto) { ok in if ok { entrada = "" } }
                }
            if c.ligado {
                Text("Pra tirar um site, desliga o Modo Code antes.")
                    .font(.system(size: 11.5)).foregroundColor(p.apagado).padding(.top, 6)
            }
        }
    }

    // MARK: peças

    enum Estilo { case fantasma, cheio, apagado }

    private func botao(_ texto: String, estilo: Estilo, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(texto)
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(12)
                .foregroundColor(estilo == .cheio ? Color(white: 0.04) : (estilo == .apagado ? p.apagado : p.texto))
                .background(RoundedRectangle(cornerRadius: 16).fill(estilo == .cheio ? (esquema == .dark ? Color.white : Flor.coral) : p.superficie2))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(estilo == .apagado || c.ocupado)
    }

    private func dois<A: View, B: View>(_ a: A, _ b: B) -> some View {
        HStack(spacing: 8) { a; b }
    }

    private func segmentado(_ opcoes: [(String, String)], atual: String, _ escolher: @escaping (String) -> Void) -> some View {
        HStack(spacing: 4) {
            ForEach(opcoes, id: \.0) { opcao in
                let id = opcao.0, nome = opcao.1
                Button(action: { escolher(id) }) {
                    Text(nome)
                        .font(.system(size: 12, weight: id == atual ? .semibold : .regular))
                        .foregroundColor(id == atual ? p.texto : p.apagado)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 11).fill(id == atual ? p.superficie2 : Color.clear))
                        .contentShape(RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(id == atual ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 14).fill(p.superficie))
    }

    private func cartoes(_ pares: [(String, String)]) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(pares.enumerated()), id: \.offset) { item in
                let par = item.element
                VStack(alignment: .leading, spacing: 2) {
                    Text(par.0).font(Fonte.numero).lineLimit(1).minimumScaleFactor(0.7)
                    Text(par.1).font(.system(size: 12)).foregroundColor(p.apagado).lineLimit(1)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(p.superficie))
            }
        }
    }
}

/// Coluna do gráfico: topo arredondado (5 pt), base quase reta (2 pt).
struct UnevenTopo: Shape {
    func path(in r: CGRect) -> Path {
        let t = min(5, r.width / 2, r.height / 2), b = min(2, r.height / 2)
        var c = Path()
        c.move(to: CGPoint(x: r.minX, y: r.maxY - b))
        c.addLine(to: CGPoint(x: r.minX, y: r.minY + t))
        c.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        c.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
        c.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + t), control: CGPoint(x: r.maxX, y: r.minY))
        c.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        c.addQuadCurve(to: CGPoint(x: r.maxX - b, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        c.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        c.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - b), control: CGPoint(x: r.minX, y: r.maxY))
        c.closeSubpath()
        return c
    }
}
