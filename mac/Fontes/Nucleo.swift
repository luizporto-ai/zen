// Ponte com o núcleo em JavaScript (o mesmo testado no Linux), rodando no JavaScriptCore do próprio macOS.
// Uma porta só: VF.chamar(nome, argsJSON) devolve {"v": resultado} em JSON.
import Foundation
import JavaScriptCore

struct ErroNucleo: Error, CustomStringConvertible {
    let description: String
}

struct Trecho: Codable, Equatable {
    let inicio: Double
    let fim: Double
    let app: String
    let seg: Int?
}

struct Barra: Decodable {
    let rotulo: String
    let seg: Int
}

struct AppTempo: Decodable {
    let app: String
    let seg: Int
}

struct Resumo: Decodable {
    let total: Int
    let anterior: Int
    let variacao: Int?
    let barras: [Barra]
    let apps: [AppTempo]
}

struct AppNome: Codable, Equatable {
    let classe: String
    let nome: String
}

struct Config: Codable, Equatable {
    var sites: [String]
    var apps: [AppNome]
    var navegadores: [String]
    var minutosAteDesligar: Double
}

private struct Envelope<T: Decodable>: Decodable {
    let v: T
}

final class Nucleo {
    private let contexto: JSContext
    private let porta: JSValue
    private var ultimoErro: String?

    init(pacote: URL) throws {
        guard let contexto = JSContext() else { throw ErroNucleo(description: "não deu pra criar o JavaScriptCore") }
        let codigo: String
        do {
            codigo = try String(contentsOf: pacote, encoding: .utf8)
        } catch {
            throw ErroNucleo(description: "não achei \(pacote.path)")
        }
        var erroAoCarregar: String?
        contexto.exceptionHandler = { _, excecao in erroAoCarregar = excecao?.toString() }
        contexto.evaluateScript(codigo)
        if let erro = erroAoCarregar { throw ErroNucleo(description: "nucleo.js: \(erro)") }
        guard let porta = contexto.objectForKeyedSubscript("VF")?.objectForKeyedSubscript("chamar"), !porta.isUndefined else {
            throw ErroNucleo(description: "nucleo.js sem VF.chamar")
        }
        self.contexto = contexto
        self.porta = porta
        contexto.exceptionHandler = { [weak self] _, excecao in self?.ultimoErro = excecao?.toString() }
    }

    /// Chama uma função da ponte (mac/ponte.js) e decodifica a resposta.
    func chamar<T: Decodable>(_ nome: String, _ args: Any?..., como: T.Type = T.self) throws -> T {
        let lista: [Any] = args.map { $0 ?? NSNull() }
        let dados = try JSONSerialization.data(withJSONObject: lista, options: [])
        guard let argsJSON = String(data: dados, encoding: .utf8) else { throw ErroNucleo(description: "\(nome): argumentos") }
        ultimoErro = nil
        let resposta = porta.call(withArguments: [nome, argsJSON])
        if let erro = ultimoErro { throw ErroNucleo(description: "\(nome): \(erro)") }
        guard let texto = resposta?.toString(), let json = texto.data(using: .utf8) else {
            throw ErroNucleo(description: "\(nome): sem resposta")
        }
        return try JSONDecoder().decode(Envelope<T>.self, from: json).v
    }

    /// Mesma chamada, sem resposta útil (ou quando ela não importa).
    func executar(_ nome: String, _ args: Any?...) {
        let lista: [Any] = args.map { $0 ?? NSNull() }
        guard let dados = try? JSONSerialization.data(withJSONObject: lista, options: []),
              let argsJSON = String(data: dados, encoding: .utf8) else { return }
        porta.call(withArguments: [nome, argsJSON])
    }
}

/// Milissegundos desde 1970, o relógio que o núcleo entende.
func ms(_ data: Date = Date()) -> Double {
    (data.timeIntervalSince1970 * 1000).rounded()
}
