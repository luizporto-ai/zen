// Escuta o macOS e corta o tempo em trechos, igual ao foco.js do GNOME:
// com o Modo Code ligado tudo conta; para quando o PC fica parado minutosAteDesligar (aí o modo desliga),
// com a tela travada e com o Mac dormindo. Nenhuma permissão: o app da frente vem do NSWorkspace e
// o tempo parado do CGEventSource. O único timer (a cada 15 s) só existe com o modo ligado.
import AppKit
import CoreGraphics

final class Foco {
    struct Avisos {
        var quaseParado: () -> Void = {}   // 1 min antes do limite
        var parado: () -> Void = {}        // bateu o limite
        var voltou: () -> Void = {}        // mexeu de novo depois do "quase"
        var ficouFora: () -> Void = {}     // voltou de tela travada / sono depois do limite
    }

    private let nucleo: Nucleo
    private let limite: TimeInterval
    private let aoFechar: (Trecho) -> Void
    var avisos = Avisos()

    private var ligado = false
    private var ativo = true
    private var travado = false
    private var dormindo = false
    private var classe: String?
    private var nome: String?
    private var segModo = 0
    private var avisouQuase = false
    private var ausenteDesde: Date?
    private var timerParado: Timer?
    private var observadores: [(NotificationCenter, NSObjectProtocol)] = []

    static let meuBundle = Bundle.main.bundleIdentifier ?? "br.app.flint.zen"

    init(nucleo: Nucleo, minutosAteDesligar: Double, aoFechar: @escaping (Trecho) -> Void) {
        self.nucleo = nucleo
        self.limite = max(2, minutosAteDesligar) * 60
        self.aoFechar = aoFechar
        lerApp(NSWorkspace.shared.frontmostApplication)

        let ws = NSWorkspace.shared.notificationCenter
        ouvir(ws, NSWorkspace.didActivateApplicationNotification) { [weak self] n in
            self?.lerApp(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
            self?.recalcular()
        }
        ouvir(ws, NSWorkspace.willSleepNotification) { [weak self] _ in self?.saiu(dormir: true) }
        ouvir(ws, NSWorkspace.didWakeNotification) { [weak self] _ in self?.voltouDe(dormir: true) }
        ouvir(ws, NSWorkspace.screensDidSleepNotification) { [weak self] _ in self?.recalcular() }
        // desligar ou sair da conta: fecha e grava o trecho na hora
        ouvir(ws, NSWorkspace.willPowerOffNotification) { [weak self] _ in
            self?.dormindo = true
            self?.recalcular()
        }
        // tela travada: aviso não documentado, mas estável há anos. Se um dia sumir, o "parado" cobre.
        let dist = DistributedNotificationCenter.default()
        ouvir(dist, Notification.Name("com.apple.screenIsLocked")) { [weak self] _ in self?.saiu(dormir: false) }
        ouvir(dist, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] _ in self?.voltouDe(dormir: false) }
    }

    private func ouvir(_ centro: NotificationCenter, _ nome: Notification.Name, _ bloco: @escaping (Notification) -> Void) {
        observadores.append((centro, centro.addObserver(forName: nome, object: nil, queue: .main, using: bloco)))
    }

    private func lerApp(_ app: NSRunningApplication?) {
        // o painel do próprio Zen não troca o app que está contando
        guard let app = app, app.bundleIdentifier != Foco.meuBundle else { return }
        classe = app.bundleIdentifier ?? app.localizedName ?? ""
        nome = app.localizedName
    }

    /// Segundos sem mouse nem teclado. Sem permissão nenhuma.
    static func segundosParado() -> TimeInterval {
        // kCGAnyInputEventType (~0): qualquer entrada. Tipos de C importados aceitam qualquer valor bruto.
        if let qualquer = CGEventType(rawValue: ~0) {
            return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: qualquer)
        }
        let tipos: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .flagsChanged]
        return tipos.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }

    func ultimoMovimento() -> Date {
        Date().addingTimeInterval(-Foco.segundosParado())
    }

    private func sinais() -> [String: Any] {
        var s: [String: Any] = ["ligado": ligado, "ativo": ativo, "travado": travado, "dormindo": dormindo]
        if let classe = classe {
            s["janela"] = ["classe": classe, "nome": nome ?? ""] as [String: Any]
        } else {
            s["janela"] = NSNull()
        }
        return s
    }

    /// fim recua o fim do trecho (ficou parado desde tal hora).
    func recalcular(agora: Date = Date(), fim: Date? = nil) {
        do {
            let fechado: Trecho? = try nucleo.chamar("atualizar", sinais(), ms(agora), fim.map { ms($0) }, como: Trecho?.self)
            if let t = fechado {
                segModo += t.seg ?? 0
                aoFechar(t)
            }
        } catch {
            NSLog("[zen] contador: %@", String(describing: error))
        }
    }

    // segBase = foco já contado neste modo antes de o app reabrir
    func ligar(segBase: Int = 0) {
        segModo = segBase
        ligado = true
        ativo = Foco.segundosParado() < limite
        avisouQuase = false
        recalcular()
        timerParado?.invalidate()
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.conferirParado() }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        timerParado = t
    }

    func desligar() {
        ligado = false
        timerParado?.invalidate()
        timerParado = nil
        recalcular()
    }

    private func conferirParado() {
        let parado = Foco.segundosParado()
        if parado >= limite {
            guard ativo else { return }
            ativo = false
            let agora = Date()
            recalcular(agora: agora, fim: agora.addingTimeInterval(-parado)) // o tempo parado não conta
            avisos.parado()
        } else if parado >= limite - 60 {
            if !avisouQuase {
                avisouQuase = true
                avisos.quaseParado()
            }
        } else {
            let voltou = avisouQuase
            avisouQuase = false
            if !ativo {
                ativo = true
                recalcular()
            }
            if voltou { avisos.voltou() }
        }
    }

    private func saiu(dormir: Bool) {
        let parado = Foco.segundosParado()
        let agora = Date()
        if ausenteDesde == nil { ausenteDesde = agora.addingTimeInterval(-parado) }
        if dormir { dormindo = true } else { travado = true }
        // já estava parado perto do limite: o trecho termina no último movimento, não agora
        recalcular(agora: agora, fim: parado >= limite - 60 ? agora.addingTimeInterval(-parado) : nil)
    }

    private func voltouDe(dormir: Bool) {
        if dormir { dormindo = false } else { travado = false }
        guard !dormindo && !travado else { return } // acordou mas a tela segue travada: espera destravar
        let fora = ausenteDesde.map { Date().timeIntervalSince($0) } ?? 0
        ausenteDesde = nil
        if ligado && fora >= limite {
            avisos.ficouFora()
        } else {
            ativo = Foco.segundosParado() < limite
            recalcular()
        }
    }

    func segundosDoModo() -> Int {
        let abertos: Int = (try? nucleo.chamar("segundosAbertos", ms(), como: Int.self)) ?? 0
        return segModo + abertos
    }

    func trechoAberto() -> Trecho? {
        (try? nucleo.chamar("aberto", ms(), como: Trecho?.self)) ?? nil
    }

    /// Fechando o app: grava o trecho (recuando pro último movimento se estava parado perto do limite).
    func encerrar() {
        let parado = Foco.segundosParado(), agora = Date()
        ligado = false
        timerParado?.invalidate()
        timerParado = nil
        recalcular(agora: agora, fim: parado >= limite - 60 ? agora.addingTimeInterval(-parado) : nil)
    }

    deinit {
        timerParado?.invalidate()
        for (centro, obs) in observadores { centro.removeObserver(obs) }
    }
}
