// O painel (docs/estudos/macos-visual.md § "O painel"): sem setinha, 360 pt, 4 pt abaixo da barra,
// centralizado no ícone e a pelo menos 10 pt da borda. Material do sistema, cantos de 16 pt
// (26 pt no macOS 26+), fecha com Esc, clique fora ou clique no ícone. Teclado funciona sem clicar antes.
import AppKit
import SwiftUI

let larguraPainel: CGFloat = 360

/// Conta da posição (testada no autoteste). icone e tela em coordenadas de tela (y pra cima).
func posicaoPainel(icone: NSRect, tela: NSRect, tamanho: NSSize, folga: CGFloat = 4, margem: CGFloat = 10) -> NSPoint {
    let xIdeal = icone.midX - tamanho.width / 2
    let x = min(max(xIdeal, tela.minX + margem), tela.maxX - tamanho.width - margem)
    let y = icone.minY - folga - tamanho.height
    return NSPoint(x: x.rounded(), y: y.rounded())
}

/// O macOS 26 (Tahoe) passou janelas pra cantos de 26 pt.
var raioPainel: CGFloat {
    ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)) ? 26 : 16
}

final class JanelaPainel: NSPanel {
    var aoEsc: () -> Void = {}
    override var canBecomeKey: Bool { true }   // sem isso o campo de texto não recebe teclado
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { aoEsc() }
}

private struct AlturaChave: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Leva a altura do SwiftUI pro painel (classe, não var capturada: o closure do SwiftUI pode ser @Sendable).
private final class Repasse {
    var altura: (CGFloat) -> Void = { _ in }
}

final class Painel: NSObject, NSWindowDelegate {
    private let janela: JanelaPainel
    private let hospedeiro: NSView
    private var fundo: NSView?
    private var monitorFora: Any?
    private var monitorTeclado: Any?
    private var ancora: NSRect?
    private(set) var aberto = false
    private(set) var fechouEm = Date.distantPast
    var aoFechar: () -> Void = {}

    init<V: View>(conteudo: V) {
        janela = JanelaPainel(contentRect: NSRect(x: 0, y: 0, width: larguraPainel, height: 300),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        let repasse = Repasse()
        let raiz = conteudo
            .frame(width: larguraPainel)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { g in Color.clear.preference(key: AlturaChave.self, value: g.size.height) })
            .onPreferenceChange(AlturaChave.self) { h in repasse.altura(h) }
        let h = NSHostingView(rootView: raiz)
        h.sizingOptions = [] // quem manda no tamanho é o painel (senão ele cresceria pra cima, por cima da barra)
        hospedeiro = h
        super.init()
        repasse.altura = { [weak self] altura in self?.mudouAltura(altura) }

        janela.isOpaque = false
        janela.backgroundColor = .clear
        janela.hasShadow = true
        janela.level = .popUpMenu
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        janela.isMovable = false
        janela.hidesOnDeactivate = false
        janela.becomesKeyOnlyIfNeeded = false
        janela.animationBehavior = .utilityWindow
        janela.isReleasedWhenClosed = false
        janela.delegate = self
        janela.aoEsc = { [weak self] in self?.fechar() }
        janela.setAccessibilityLabel("Zen")
        montarFundo()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(acessibilidadeMudou),
                                                          name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    /// Material do sistema; opaco com "Reduzir transparência"; borda com "Aumentar contraste".
    private func montarFundo() {
        let raio = raioPainel
        let ws = NSWorkspace.shared
        let caixa: NSView
        if ws.accessibilityDisplayShouldReduceTransparency {
            caixa = NSView()
            caixa.wantsLayer = true
            caixa.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            caixa.layer?.cornerRadius = raio
            caixa.layer?.masksToBounds = true
        } else if let vidro = Painel.vidro(raio: raio) {
            caixa = vidro
        } else {
            let efeito = NSVisualEffectView()
            efeito.material = .popover
            efeito.blendingMode = .behindWindow
            efeito.state = .active
            efeito.maskImage = Painel.mascara(raio: raio) // canto arredondado de verdade (a sombra segue)
            caixa = efeito
        }
        if ws.accessibilityDisplayShouldIncreaseContrast {
            caixa.wantsLayer = true
            caixa.layer?.cornerRadius = raio
            caixa.layer?.borderWidth = 1
            caixa.layer?.borderColor = NSColor.separatorColor.cgColor
        }
        hospedeiro.removeFromSuperview()
        hospedeiro.frame = caixa.bounds
        hospedeiro.autoresizingMask = [.width, .height]
        if let vidro = caixa as? VidroComConteudo {
            vidro.colocar(hospedeiro)
        } else {
            caixa.addSubview(hospedeiro)
        }
        janela.contentView = caixa
        fundo = caixa
        janela.invalidateShadow()
    }

    static func mascara(raio: CGFloat) -> NSImage {
        let lado = raio * 2 + 1
        let img = NSImage(size: NSSize(width: lado, height: lado), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: raio, yRadius: raio).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: raio, left: raio, bottom: raio, right: raio)
        img.resizingMode = .stretch
        return img
    }

    /// macOS 26+: vidro só na moldura (o conteúdo continua opaco). Só existe compilando com o SDK 26.
    static func vidro(raio: CGFloat) -> NSView? {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            return VidroTahoe(raio: raio)
        }
        #endif
        return nil
    }

    @objc private func acessibilidadeMudou() {
        montarFundo()
    }

    private func mudouAltura(_ altura: CGFloat) {
        guard altura > 0 else { return }
        var f = janela.frame
        let topo = f.maxY
        f.size = NSSize(width: larguraPainel, height: ceil(altura))
        f.origin.y = topo - f.size.height // cresce pra baixo: o topo fica colado na barra
        janela.setFrame(f, display: true)
        janela.invalidateShadow()
        if aberto, let a = ancora { posicionar(abaixoDe: a) }
    }

    private func posicionar(abaixoDe icone: NSRect) {
        let tela = (NSScreen.screens.first { $0.frame.intersects(icone) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let tamanho = janela.frame.size
        janela.setFrameOrigin(posicaoPainel(icone: icone, tela: tela, tamanho: tamanho))
    }

    /// icone nil = ícone escondido (notch): abre no topo, no meio da tela principal.
    func mostrar(abaixoDe icone: NSRect?) {
        let a = icone ?? {
            let t = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
            return NSRect(x: t.midX - 11, y: t.maxY, width: 22, height: 0)
        }()
        ancora = a
        posicionar(abaixoDe: a)
        aberto = true
        janela.makeKeyAndOrderFront(nil)
        janela.orderFrontRegardless()
        // clique em outro app ou na mesa fecha
        monitorFora = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.fechar()
        }
        // Esc fecha mesmo com o cursor num campo de texto
        monitorTeclado = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == 53 { self?.fechar(); return nil }
            return e
        }
    }

    func fechar() {
        guard aberto else { return }
        aberto = false
        fechouEm = Date()
        if let m = monitorFora { NSEvent.removeMonitor(m) }
        if let m = monitorTeclado { NSEvent.removeMonitor(m) }
        monitorFora = nil
        monitorTeclado = nil
        janela.orderOut(nil)
        aoFechar()
    }

    func windowDidResignKey(_ notification: Notification) {
        fechar()
    }
}

/// Fundo que embrulha o conteúdo (o vidro do Tahoe tem um contentView próprio).
protocol VidroComConteudo: AnyObject {
    func colocar(_ vista: NSView)
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
final class VidroTahoe: NSGlassEffectView, VidroComConteudo {
    init(raio: CGFloat) {
        super.init(frame: .zero)
        cornerRadius = raio
    }

    required init?(coder: NSCoder) { nil }

    func colocar(_ vista: NSView) {
        contentView = vista
    }
}
#endif
