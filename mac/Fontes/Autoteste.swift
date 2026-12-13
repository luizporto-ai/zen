// Conferências que rodam sem gente olhando (CI num Mac do GitHub): núcleo, flor, posição do painel,
// tempo parado, arquivos e um retrato de cada tela (ZEN_PRINTS=pasta grava os PNGs).
import AppKit
import SwiftUI

@MainActor
enum Autoteste {
    private static var falhas = 0

    private static func conferir(_ ok: Bool, _ nome: String, _ detalhe: String = "") {
        print("\(ok ? "ok  " : "FALHOU") \(nome)\(detalhe.isEmpty ? "" : " — \(detalhe)")")
        if !ok { falhas += 1 }
    }

    static func rodar() -> Bool {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent("zen-autoteste-\(getpid())")
        setenv("ZEN_DADOS", pasta.path, 1) // antes de qualquer uso de Dados
        print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString), \(arquitetura())")

        guard let url = Bundle.main.url(forResource: "nucleo", withExtension: "js"),
              let nucleo = try? Nucleo(pacote: url) else {
            conferir(false, "carrega o nucleo.js de dentro do app")
            return false
        }
        conferir(true, "carrega o nucleo.js de dentro do app")

        let d: String? = try? nucleo.chamar("duracao", 5400, como: String.self)
        conferir(d == "1h 30m", "núcleo responde pela ponte", d ?? "nil")

        // a flor do Swift é a mesma do zen-svg.js
        if let selo: String = try? nucleo.chamar("selo", como: String.self) {
            let doJS = numeros(selo), doSwift = Flor.numeros()
            let maiorDif = zip(doJS, doSwift).map { abs($0 - $1) }.max() ?? 99
            conferir(doJS.count == doSwift.count && maiorDif <= 0.06, "flor igual à do núcleo", "\(doSwift.count) números, maior diferença \(maiorDif)")
        } else {
            conferir(false, "flor igual à do núcleo", "sem SELO")
        }

        // posição do painel
        let tela = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let tam = NSSize(width: 360, height: 400)
        let meio = posicaoPainel(icone: NSRect(x: 700, y: 875, width: 24, height: 24), tela: tela, tamanho: tam)
        conferir(meio == NSPoint(x: 532, y: 471), "painel centralizado no ícone, 4 pt abaixo", "\(meio)")
        let borda = posicaoPainel(icone: NSRect(x: 1420, y: 875, width: 24, height: 24), tela: tela, tamanho: tam)
        conferir(borda.x == 1440 - 360 - 10, "painel a 10 pt da borda direita", "\(borda)")
        let segunda = posicaoPainel(icone: NSRect(x: 1450, y: 1055, width: 24, height: 24),
                                    tela: NSRect(x: 1440, y: 0, width: 1920, height: 1055), tamanho: tam)
        conferir(segunda.x == 1450, "painel no segundo monitor, a 10 pt da borda esquerda", "\(segunda)")

        // tempo parado sem permissão
        conferir(CGEventType(rawValue: ~0) != nil, "kCGAnyInputEventType existe")
        let parado = Foco.segundosParado()
        conferir(parado >= 0, "lê o tempo parado sem permissão", String(format: "%.0f s", parado))

        // contagem: tudo conta, o tempo parado não
        _ = try? nucleo.chamar("configurar", nil, como: Config.self)
        let s: [String: Any] = ["ligado": true, "ativo": true, "travado": false, "dormindo": false,
                                "janela": ["classe": "net.whatsapp.WhatsApp", "nome": "WhatsApp"]]
        _ = try? nucleo.chamar("atualizar", s, 0, nil, como: Trecho?.self)
        var parou = s
        parou["ativo"] = false
        let t: Trecho? = (try? nucleo.chamar("atualizar", parou, 600_000, 300_000, como: Trecho?.self)) ?? nil
        conferir(t?.app == "WhatsApp" && t?.seg == 300, "conta qualquer app e corta no último movimento", "\(String(describing: t))")

        // arquivos
        Dados.gravarJSON("teste.json", ["a": 1])
        conferir((Dados.lerJSON("teste.json") as? [String: Any])?["a"] as? Int == 1, "grava e lê JSON", Dados.pasta.path)
        Dados.anexarLinha("teste.jsonl", "um")
        Dados.anexarLinha("teste.jsonl", "dois")
        conferir(Dados.lerTexto("teste.jsonl") == "um\ndois\n", "anexa linhas")

        // o app inteiro sobe sem quebrar (com o hosts de verdade, sem mexer nele)
        let controle = Controle(nucleo: nucleo)
        conferir(!controle.ligado || Bloqueio.textoDoHosts().contains("# >>> zen"), "estado vem do /etc/hosts")
        conferir(controle.config.minutosAteDesligar == 5 && controle.config.sites.contains("instagram.com"), "config padrão do Mac")
        conferir(controle.fala.hasPrefix("Bora focar?"), "Zen fala", controle.fala)
        _ = Painel(conteudo: PainelView(c: controle))
        conferir(true, "monta o painel")

        if let destino = ProcessInfo.processInfo.environment["ZEN_PRINTS"] {
            retratos(controle, em: URL(fileURLWithPath: destino, isDirectory: true))
        }
        try? FileManager.default.removeItem(at: pasta)
        print(falhas == 0 ? "TUDO OK" : "\(falhas) FALHA(S)")
        return falhas == 0
    }

    private static func numeros(_ texto: String) -> [Double] {
        let re = try? NSRegularExpression(pattern: "-?\\d+(?:\\.\\d+)?")
        let r = NSRange(texto.startIndex..., in: texto)
        return (re?.matches(in: texto, range: r) ?? []).compactMap { m in
            Range(m.range, in: texto).flatMap { Double(texto[$0]) }
        }
    }

    private static func arquitetura() -> String {
        #if arch(arm64)
        return "Apple Silicon"
        #else
        return "Intel"
        #endif
    }

    /// Um PNG de cada tela, claro e escuro, mais o ícone da barra nos dois fundos.
    private static func retratos(_ c: Controle, em pasta: URL) {
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        let casos: [(String, Controle.Tela, Controle.Aba)] = [
            ("principal-foco", .principal, .foco), ("principal-stats", .principal, .stats),
            ("principal-bloqueios", .principal, .bloqueios), ("pergunta", .pergunta, .foco),
        ]
        for (nome, tela, aba) in casos {
            c.tela = tela
            c.aba = aba
            for esquema in [ColorScheme.light, .dark] {
                let vista = PainelView(c: c)
                    .background(esquema == .dark ? Color(white: 0.12) : Color(white: 0.93))
                    .environment(\.colorScheme, esquema)
                let r = ImageRenderer(content: vista)
                r.scale = 2
                gravarPNG(r.nsImage, pasta.appendingPathComponent("\(nome)-\(esquema == .dark ? "escuro" : "claro").png"), nome)
            }
        }
        // ícone da barra como o macOS pinta o template: preto no claro, branco no escuro
        for (cheia, rotulo) in [(false, "desligado"), (true, "ligado")] {
            for escuro in [false, true] {
                let base = Flor.iconeBarra(cheia: cheia)
                // pinta o template numa imagem transparente própria (como o macOS faz), depois põe no fundo
                let pintado = NSImage(size: base.size, flipped: false) { r in
                    base.draw(in: r)
                    (escuro ? NSColor.white : NSColor.black).set()
                    r.fill(using: .sourceAtop)
                    return true
                }
                let img = NSImage(size: NSSize(width: 120, height: 44), flipped: false) { r in
                    (escuro ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.92, alpha: 1)).setFill()
                    r.fill()
                    pintado.draw(in: NSRect(x: 12, y: 13, width: 18, height: 18))
                    if cheia {
                        let texto = NSAttributedString(string: "47m", attributes: [
                            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                            .foregroundColor: escuro ? NSColor.white : NSColor.black])
                        texto.draw(at: NSPoint(x: 34, y: 13))
                    }
                    return true
                }
                gravarPNG(img, pasta.appendingPathComponent("barra-\(rotulo)-\(escuro ? "escuro" : "claro").png"), "barra")
            }
        }
    }

    private static func gravarPNG(_ img: NSImage?, _ url: URL, _ nome: String) {
        guard let img = img, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            conferir(false, "retrato \(nome)")
            return
        }
        try? png.write(to: url)
        conferir(true, "retrato \(url.lastPathComponent)", "\(Int(img.size.width))×\(Int(img.size.height)) pt")
    }
}
