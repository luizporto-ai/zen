// Entrada do Zen no Mac: app de barra (sem Dock, sem ⌘Tab), ícone + painel + Zen.
// --autoteste roda as conferências sem abrir nada (usado no CI, que não tem gente olhando).
import AppKit
import Carbon
import SwiftUI

@main
enum Principal {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--autoteste") {
            exit(Autoteste.rodar() ? 0 : 1)
        }
        let app = NSApplication.shared
        let delegado = AppDelegate()
        app.delegate = delegado
        app.setActivationPolicy(.accessory)
        app.run()
        _ = delegado
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controle: Controle!
    private var painel: Painel!
    private var barra: BarraItem!
    private var atalho: Atalho?
    private var observador: Any?

    static let chaveTexto = "esconderTextoNaBarra"

    func applicationDidFinishLaunching(_ notification: Notification) {
        // uma cópia só (o LaunchAgent e um duplo clique podem abrir duas)
        let meu = Bundle.main.bundleIdentifier ?? "br.app.flint.zen"
        // se duas abrirem juntas, só a mais nova sai (senão as duas se fecham e o KeepAlive não reabre)
        let eu = NSRunningApplication.current
        let outras = NSRunningApplication.runningApplications(withBundleIdentifier: meu).filter { $0 != eu }
        let minhaHora = eu.launchDate ?? Date()
        if outras.contains(where: { ($0.launchDate ?? .distantFuture) < minhaHora
                                    || (($0.launchDate ?? .distantFuture) == minhaHora && $0.processIdentifier < eu.processIdentifier) }) {
            NSApp.terminate(nil)
            return
        }
        let nucleo: Nucleo
        do {
            guard let pacote = Bundle.main.url(forResource: "nucleo", withExtension: "js") else {
                throw ErroNucleo(description: "nucleo.js não está dentro do app")
            }
            nucleo = try Nucleo(pacote: pacote)
        } catch {
            let alerta = NSAlert()
            alerta.messageText = "O Zen não achou os arquivos dele"
            alerta.informativeText = "Rode ./instalar.sh de novo na pasta do Zen.\n\n\(error)"
            alerta.runModal()
            NSApp.terminate(nil)
            return
        }

        controle = Controle(nucleo: nucleo)
        painel = Painel(conteudo: PainelView(c: controle))
        barra = BarraItem(aoClicar: { [weak self] in self?.alternarPainel() },
                          menuDireito: { [weak self] in self?.montarMenu() ?? NSMenu() })
        painel.aoFechar = { [weak self] in
            self?.barra.realcar(false)
            self?.controle.painelFechou()
        }
        controle.aoMudarBarra = { [weak self] in self?.atualizarBarra() }
        atualizarBarra()
        atalho = Atalho { [weak self] in self?.alternarPainel() }
        // só pro CI: abre o painel sozinho numa aba pra tirar um print real da tela
        if let aba = ProcessInfo.processInfo.environment["ZEN_ABRIR"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.controle.aba = Controle.Aba(rawValue: aba) ?? .foco
                self?.alternarPainel()
                self?.controle.aba = Controle.Aba(rawValue: aba) ?? .foco
            }
        }
        observador = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.controle?.encerrar()
        }
    }

    private func atualizarBarra() {
        let esconder = UserDefaults.standard.bool(forKey: AppDelegate.chaveTexto)
        barra.atualizar(ligado: controle.ligado, minutos: controle.segundos / 60, mostrarTexto: !esconder)
    }

    private func alternarPainel() {
        if painel.aberto {
            painel.fechar()
            return
        }
        // o clique no ícone já fechou o painel (perdeu o foco) uma fração de segundo antes: não reabre
        if Date().timeIntervalSince(painel.fechouEm) < 0.3 { return }
        controle.painelAbriu()
        barra.realcar(true)
        painel.mostrar(abaixoDe: barra.moldura)
    }

    private func montarMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(item("Abrir o Zen", #selector(abrir)))
        m.addItem(.separator())
        let texto = item("Mostrar o tempo na barra", #selector(alternarTexto))
        texto.state = UserDefaults.standard.bool(forKey: AppDelegate.chaveTexto) ? .off : .on
        m.addItem(texto)
        let login = item("Iniciar com o Mac", #selector(alternarLogin))
        login.state = Login.ativo ? .on : .off
        m.addItem(login)
        let dica = NSMenuItem(title: "Atalho pra abrir: ⌃⌥⌘V", action: nil, keyEquivalent: "")
        dica.isEnabled = false
        m.addItem(dica)
        m.addItem(item("Ver no GitHub", #selector(abrirGitHub)))
        m.addItem(.separator())
        let sair = item("Sair do Zen", #selector(sair))
        sair.keyEquivalent = "q"
        sair.keyEquivalentModifierMask = .command
        m.addItem(sair)
        return m
    }

    private func item(_ titulo: String, _ acao: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: titulo, action: acao, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func abrir() {
        DispatchQueue.main.async { [weak self] in self?.alternarPainel() }
    }

    @objc private func alternarTexto() {
        let d = UserDefaults.standard
        d.set(!d.bool(forKey: AppDelegate.chaveTexto), forKey: AppDelegate.chaveTexto)
        atualizarBarra()
    }

    @objc private func alternarLogin() {
        if Login.ativo {
            Login.desligar()
        } else {
            do { try Login.ligar() } catch { NSLog("[zen] login: %@", String(describing: error)) }
        }
    }

    @objc private func abrirGitHub() {
        if let url = URL(string: "https://github.com/luizporto-ai/zen") { NSWorkspace.shared.open(url) }
    }

    @objc private func sair() {
        NSApp.terminate(nil)
    }
}

/// Atalho global ⌃⌥⌘V: abre o painel mesmo com o ícone escondido atrás do notch. Não pede permissão.
final class Atalho {
    private var ref: EventHotKeyRef?
    private var tratador: EventHandlerRef?
    private static var acao: () -> Void = {}

    init?(_ acao: @escaping () -> Void) {
        Atalho.acao = acao
        var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let instalou = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { Atalho.acao() }
            return noErr
        }, 1, &tipo, nil, &tratador)
        guard instalou == noErr else { return nil }
        let id = EventHotKeyID(signature: OSType(0x5646_4F43), id: 1) // 'VFOC'
        let modificadores = UInt32(cmdKey | optionKey | controlKey)
        guard RegisterEventHotKey(UInt32(kVK_ANSI_V), modificadores, id, GetApplicationEventTarget(), 0, &ref) == noErr else {
            NSLog("[zen] o atalho ⌃⌥⌘V já é de outro app")
            return nil
        }
    }

    deinit {
        if let r = ref { UnregisterEventHotKey(r) }
        if let t = tratador { RemoveEventHandler(t) }
    }
}
