// O cérebro do app, igual ao extension.js do GNOME: liga e desliga o Modo Code, desliga sozinho com o PC
// parado, recupera o trecho de quando o Mac apagou e alimenta as telas. O /etc/hosts é a verdade:
// se o bloco está lá, o modo está ligado.
import AppKit
import Combine

final class Controle: ObservableObject {
    enum Tela { case principal, pergunta, certeza }
    enum Aba: String, CaseIterable { case foco, stats, bloqueios }

    static let esperaSeg = 60

    @Published var tela: Tela = .principal
    @Published var aba: Aba = .foco
    @Published var periodo = "semana"
    @Published private(set) var ligado = false
    @Published private(set) var sites: [String] = []
    @Published var aviso: String?
    @Published private(set) var restante = Controle.esperaSeg
    @Published private(set) var ocupado = false
    /// muda a cada minuto e a cada abertura do painel: faz as telas lerem os números de novo
    @Published private(set) var tique = 0

    let nucleo: Nucleo
    private(set) var config: Config
    private(set) var foco: Foco!
    private var inicio: Double = 0           // ms em que o modo ligou
    private var pedidoEm: Date?               // quando o pedir-off automático saiu
    private var timerMinuto: Timer?
    private var timerEspera: Timer?
    private var timerSoltar: Timer?
    var aoMudarBarra: () -> Void = {}

    init(nucleo: Nucleo) {
        self.nucleo = nucleo
        let salvo = Dados.lerJSON("config.json")
        let base: Config? = try? nucleo.chamar("configurar", salvo, como: Config.self)
        config = base ?? Config(sites: [], apps: [], navegadores: [], minutosAteDesligar: 5)
        Dados.gravarCodable("config.json", config) // deixa o arquivo à mão (e já migrado)
        sites = config.sites

        // o hosts é a verdade (reinício, app reaberto)
        let estado = Dados.lerJSON("estado.json") as? [String: Any] ?? [:]
        let trancado: Bool = (try? nucleo.chamar("temBloco", Bloqueio.textoDoHosts(), como: Bool.self)) ?? false
        let ligadoAntes = estado["ligado"] as? Bool ?? false
        let inicioAntes = (estado["inicio"] as? NSNumber)?.doubleValue ?? 0
        let ultimoMovimento = (estado["ultimoMovimento"] as? NSNumber)?.doubleValue
        let limiteMs = config.minutosAteDesligar * 60_000
        // voltou depois de ficar parado mais que o limite (Mac desligado, app fechado): o modo acabou
        let ficouFora = trancado && ultimoMovimento.map { ms() - $0 >= limiteMs } == true
        ligado = trancado && !ficouFora
        inicio = ligado ? (ligadoAntes && inicioAntes > 0 ? inicioAntes : ms()) : 0

        // o Mac apagou com um trecho aberto: o último retrato dele (de no máximo 1 min atrás) entra no histórico
        if let perdido: Trecho = (try? nucleo.chamar("recuperar", Dados.lerJSON("aberto.json"), como: Trecho?.self)) ?? nil {
            anexar(perdido)
        }
        Dados.gravarJSON("aberto.json", nil)

        foco = Foco(nucleo: nucleo, minutosAteDesligar: config.minutosAteDesligar) { [weak self] t in
            self?.anexar(t)
            Dados.gravarJSON("aberto.json", nil)
        }
        foco.avisos = Foco.Avisos(
            quaseParado: { [weak self] in self?.prepararDesligar() },
            parado: { [weak self] in self?.desligarSozinho() },
            voltou: { [weak self] in self?.cancelarDesligar() },
            ficouFora: { [weak self] in self?.desligarSozinho() }
        )
        if ligado {
            let ja: Int = (try? nucleo.chamar("somaEntre", Dados.lerTexto("foco.jsonl"), inicio, ms(), como: Int.self)) ?? 0
            foco.ligar(segBase: ja)
        }
        ajustarMinuto()
        if ficouFora {
            gravarEstado()
            aviso = textoDesligou()
            soltarSites()
        }
    }

    private func anexar(_ t: Trecho) {
        guard let linha: String = try? nucleo.chamar("paraLinha", ["inicio": t.inicio, "fim": t.fim, "app": t.app, "seg": t.seg ?? 0], como: String.self) else { return }
        Dados.anexarLinha("foco.jsonl", linha)
    }

    // MARK: o que as telas leem

    var segundos: Int { foco.segundosDoModo() }

    func duracao(_ seg: Int) -> String {
        (try? nucleo.chamar("duracao", seg, como: String.self)) ?? "\(seg / 60) min"
    }

    /// trechos gravados + o que está aberto agora, no formato do foco.jsonl
    private func historico() -> String {
        var texto = Dados.lerTexto("foco.jsonl")
        if let a = foco.trechoAberto(),
           let linha: String = try? nucleo.chamar("paraLinha", ["inicio": a.inicio, "fim": a.fim, "app": a.app, "seg": 0], como: String.self) {
            texto += linha + "\n"
        }
        return texto
    }

    func resumo(_ tipo: String) -> Resumo? {
        try? nucleo.chamar("resumo", historico(), tipo, ms(), como: Resumo.self)
    }

    func diasSeguidos() -> Int {
        (try? nucleo.chamar("diasSeguidos", historico(), ms(), como: Int.self)) ?? 0
    }

    var cara: Cara {
        switch tela {
        case .pergunta: return .duvida
        case .certeza: return .triste
        case .principal: return ligado ? .foco : .dorme
        }
    }

    var subtitulo: String {
        switch cara {
        case .foco, .pisca: return "protegendo seu foco"
        case .duvida: return "desconfiado"
        case .triste: return "esperando você pensar"
        case .dorme: return "dormindo"
        }
    }

    var fala: String {
        if tela == .pergunta { return "Desligar agora vai te ajudar? Ou é a vontade de abrir o Instagram falando?" }
        if tela == .certeza { return "Tem certeza? Respira \(Controle.esperaSeg) segundos comigo. Se ainda quiser depois, eu libero." }
        if let a = aviso { return a }
        if !ligado { return "Bora focar? Liga o Modo Code e eu tranco as distrações." }
        return "\(duracao(segundos)) de foco real. Instagram, TikTok e YouTube estão trancados. Segue o jogo."
    }

    // MARK: painel

    func painelAbriu() {
        tela = .principal
        tique += 1
    }

    func painelFechou() {
        pararEspera()
        tela = .principal
        aviso = nil // o aviso já foi lido
    }

    func irPara(_ t: Tela) {
        pararEspera()
        aviso = nil
        tela = t
        if t == .certeza { comecarEspera() }
    }

    // MARK: ligar e desligar

    func alternar() {
        if ligado { irPara(.pergunta) } else { ligarModo() }
    }

    func ligarModo() {
        guard !ocupado else { return }
        pararSoltar()
        let dominios: [String] = (try? nucleo.chamar("expandir", config.sites, como: [String].self)) ?? []
        ocupado = true
        Bloqueio.trancar(dominios) { [weak self] r in
            guard let self = self else { return }
            self.ocupado = false
            switch r {
            case .success:
                self.mudarEstado(true)
                self.foco.ligar(segBase: 0)
                self.aviso = Bloqueio.firefoxComDNSSeguro()
                    ? "Trancado. O Firefox está com DNS seguro: fecha e abre ele pro bloqueio pegar lá."
                    : "Trancado. Recarrega as abas que já estavam abertas, aí o bloqueio pega nelas também."
            case .failure(let e):
                NSLog("[zen] não consegui trancar: %@", e.description)
                self.aviso = e.description.contains("instalar.sh") ? e.description : "Não consegui trancar. Roda o instalar.sh de novo."
            }
            self.aoMudarBarra()
        }
    }

    private func comecarEspera() {
        restante = Controle.esperaSeg
        // o relógio que vale é o do ajudante: sem esse pedido, o off de daqui a 60 s é recusado
        Bloqueio.pedirDesligar { r in
            if case .failure(let e) = r { NSLog("[zen] pedido de desligar: %@", e.description) }
        }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] t in
            guard let self = self else { return t.invalidate() }
            self.restante = max(0, self.restante - 1)
            if self.restante == 0 { t.invalidate() }
        }
        RunLoop.main.add(t, forMode: .common)
        timerEspera = t
    }

    private func pararEspera() {
        timerEspera?.invalidate()
        timerEspera = nil
        restante = Controle.esperaSeg
    }

    func desligarModo() {
        guard restante == 0, !ocupado else { return }
        ocupado = true
        Bloqueio.destrancar { [weak self] r in
            guard let self = self else { return }
            self.ocupado = false
            switch r {
            case .success:
                self.foco.desligar()
                self.mudarEstado(false)
                self.aviso = "Destrancado. Quando quiser voltar, tô aqui."
            case .failure(let e):
                NSLog("[zen] não consegui destrancar: %@", e.description)
                self.aviso = e.description.contains("espere")
                    ? "Quase: espera mais uns segundos e tenta de novo."
                    : (e.description.contains("instalar.sh") ? e.description : "Não consegui destrancar. Roda o instalar.sh de novo.")
            }
            self.pararEspera()
            self.tela = .principal
            self.aoMudarBarra()
        }
    }

    private func textoDesligou() -> String {
        "Desliguei o Modo Code: o Mac ficou \(Int(config.minutosAteDesligar)) min parado. Quando voltar, é só ligar de novo."
    }

    // 1 min antes do limite: pede ao ajudante agora pra poder soltar os sites na hora certa
    private func prepararDesligar() {
        guard ligado else { return }
        Bloqueio.pedirDesligar { [weak self] r in
            switch r {
            case .success: self?.pedidoEm = Date()
            case .failure(let e): NSLog("[zen] pedido de desligar (parado): %@", e.description)
            }
        }
    }

    // mexeu antes do limite: o modo continua, e o pedido sai do hosts (on de novo grava o bloco sem ele)
    private func cancelarDesligar() {
        guard ligado, pedidoEm != nil else { return }
        pedidoEm = nil
        let dominios: [String] = (try? nucleo.chamar("expandir", config.sites, como: [String].self)) ?? []
        Bloqueio.trancar(dominios) { r in
            if case .failure(let e) = r { NSLog("[zen] cancelar o desligar: %@", e.description) }
        }
    }

    private func desligarSozinho() {
        guard ligado else { return }
        foco.desligar()
        mudarEstado(false)
        pararEspera()
        tela = .principal
        aviso = textoDesligou()
        aoMudarBarra()
        soltarSites()
    }

    // o modo já aparece desligado; os sites soltam quando o ajudante aceitar (55 s depois do pedido)
    private func soltarSites() {
        timerSoltar?.invalidate()
        timerSoltar = nil
        let agendar = { [weak self] in
            guard let self = self else { return }
            let pedido = self.pedidoEm ?? Date().addingTimeInterval(-56)
            let espera = max(1, pedido.addingTimeInterval(56).timeIntervalSinceNow)
            let t = Timer(timeInterval: espera, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                self.timerSoltar = nil
                self.pedidoEm = nil
                guard !self.ligado else { return }
                Bloqueio.destrancar { [weak self] r in
                    if case .failure(let e) = r {
                        NSLog("[zen] soltar os sites: %@", e.description)
                        // a tela diz desligado: se os sites seguem trancados, tem que dizer
                        self?.aviso = "Desliguei o Modo Code, mas os sites ainda estão trancados. Liga e desliga de novo pra soltar."
                    }
                }
            }
            RunLoop.main.add(t, forMode: .common)
            self.timerSoltar = t
        }
        if let p = pedidoEm, Date().timeIntervalSince(p) < 9 * 60 {
            agendar()
            return
        }
        Bloqueio.pedirDesligar { [weak self] r in
            switch r {
            case .success: self?.pedidoEm = Date()
            case .failure(let e):
                NSLog("[zen] pedido de desligar (soltar): %@", e.description)
                self?.pedidoEm = nil
            }
            agendar()
        }
    }

    private func pararSoltar() {
        timerSoltar?.invalidate()
        timerSoltar = nil
        pedidoEm = nil
    }

    private func mudarEstado(_ novo: Bool) {
        ligado = novo
        inicio = novo ? ms() : 0
        gravarEstado()
        ajustarMinuto()
    }

    private func gravarEstado() {
        Dados.gravarJSON("estado.json", ["ligado": ligado, "inicio": inicio, "ultimoMovimento": ms(foco?.ultimoMovimento() ?? Date())])
    }

    // o único timer fixo, 1x por minuto e só com o modo ligado: número da barra + retrato do trecho aberto
    private func ajustarMinuto() {
        if ligado && timerMinuto == nil {
            let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.tique += 1
                self.aoMudarBarra()
                if let a = self.foco.trechoAberto() {
                    Dados.gravarJSON("aberto.json", ["inicio": a.inicio, "fim": a.fim, "app": a.app])
                }
                self.gravarEstado() // se a luz cair, a volta sabe há quanto tempo o Mac estava parado
            }
            t.tolerance = 5
            RunLoop.main.add(t, forMode: .common)
            timerMinuto = t
        } else if !ligado {
            timerMinuto?.invalidate()
            timerMinuto = nil
        }
    }

    // MARK: lista de bloqueio

    func adicionarSite(_ entrada: String, feito: @escaping (Bool) -> Void) {
        guard let d: String = (try? nucleo.chamar("normalizar", entrada, como: String?.self)) ?? nil else {
            aviso = "Esse endereço não parece um site. Tenta algo tipo x.com."
            return feito(false)
        }
        if sites.contains(d) { return feito(true) }
        Bloqueio.protecao(d) { [weak self] motivo in
            guard let self = self else { return }
            if let motivo = motivo {
                self.aviso = "Não dá pra bloquear \(d): é \(motivo). Bloquear isso deixaria o Mac inseguro."
                return feito(false)
            }
            self.salvarSites(self.sites + [d])
            feito(true)
        }
    }

    // com o modo ligado não dá pra tirar site: seria um jeito de pular o atrito
    func removerSite(_ site: String) {
        guard !ligado else { return }
        salvarSites(sites.filter { $0 != site })
    }

    private func salvarSites(_ lista: [String]) {
        config.sites = lista
        sites = lista
        Dados.gravarCodable("config.json", config)
        guard ligado else { return }
        let dominios: [String] = (try? nucleo.chamar("expandir", lista, como: [String].self)) ?? []
        Bloqueio.trancar(dominios) { [weak self] r in
            if case .failure(let e) = r {
                NSLog("[zen] não consegui reaplicar o bloqueio: %@", e.description)
                self?.aviso = "Salvei a lista, mas não consegui reaplicar o bloqueio agora."
            }
        }
    }

    // MARK: saindo

    func encerrar() {
        timerMinuto?.invalidate()
        timerSoltar?.invalidate()
        gravarEstado() // antes de fechar o trecho: o último movimento é o de agora
        foco.encerrar()
    }
}
