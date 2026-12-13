// O ícone na barra de menus (docs/estudos/macos-visual.md § "O ícone na barra" e § "Os cliques").
import AppKit

final class BarraItem: NSObject {
    private let item: NSStatusItem
    private let aoClicar: () -> Void
    private let menuDireito: () -> NSMenu

    init(aoClicar: @escaping () -> Void, menuDireito: @escaping () -> NSMenu) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.aoClicar = aoClicar
        self.menuDireito = menuDireito
        super.init()
        item.autosaveName = "zen"      // quem arrasta com ⌘ não perde a posição
        item.behavior = .removalAllowed
        if let b = item.button {
            b.target = self
            b.action = #selector(clicou(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.imagePosition = .imageLeading
            b.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular) // largura não pula
            b.setAccessibilityLabel("Zen")
        }
        atualizar(ligado: false, minutos: nil, mostrarTexto: true)
    }

    /// Desligado: flor vazada. Ligado: flor cheia e "47m" ao lado (a não ser que a pessoa esconda o texto).
    func atualizar(ligado: Bool, minutos: Int?, mostrarTexto: Bool) {
        guard let b = item.button else { return }
        b.image = Flor.iconeBarra(cheia: ligado)
        if ligado, mostrarTexto, let m = minutos {
            b.title = " \(m)m"
            item.length = NSStatusItem.variableLength
        } else {
            b.title = ""
            item.length = NSStatusItem.squareLength
        }
        b.toolTip = ligado ? "Zen: Modo Code ligado" : "Zen"
    }

    func realcar(_ sim: Bool) {
        item.button?.highlight(sim)
    }

    /// Onde o ícone está, em coordenadas de tela (nil se o macOS escondeu, por exemplo atrás do notch).
    var moldura: NSRect? {
        guard let janela = item.button?.window else { return nil }
        let r = janela.frame
        return NSScreen.screens.contains { $0.frame.intersects(r) } ? r : nil
    }

    var tela: NSScreen? { item.button?.window?.screen }

    @objc private func clicou(_ sender: NSStatusBarButton) {
        let evento = NSApp.currentEvent
        if evento?.type == .rightMouseUp || evento?.modifierFlags.contains(.control) == true {
            // menu do clique direito: entra só agora e sai logo, pra não roubar o clique esquerdo
            item.menu = menuDireito()
            item.button?.performClick(nil)
            item.menu = nil
        } else {
            aoClicar()
        }
    }
}
