// Os arquivos do Zen: os mesmos do Linux (config.json, estado.json, foco.jsonl, aberto.json),
// em ~/Library/Application Support/Zen. Nada sai do computador.
import Foundation

enum Dados {
    /// ZEN_DADOS troca a pasta (só pro autoteste e pro CI).
    static let pasta: URL = {
        if let outra = ProcessInfo.processInfo.environment["ZEN_DADOS"], !outra.isEmpty {
            return URL(fileURLWithPath: outra, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Zen", isDirectory: true)
    }()

    private static func caminho(_ nome: String) -> URL {
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        return pasta.appendingPathComponent(nome)
    }

    static func lerTexto(_ nome: String) -> String {
        (try? String(contentsOf: caminho(nome), encoding: .utf8)) ?? ""
    }

    /// O JSON salvo, já como objeto (dicionário, lista...), ou nil se não existe ou está quebrado.
    static func lerJSON(_ nome: String) -> Any? {
        guard let dados = try? Data(contentsOf: caminho(nome)), !dados.isEmpty else { return nil }
        let valor = try? JSONSerialization.jsonObject(with: dados, options: [.fragmentsAllowed])
        return valor is NSNull ? nil : valor
    }

    static func gravarJSON(_ nome: String, _ valor: Any?) {
        let objeto = valor ?? NSNull()
        guard let dados = try? JSONSerialization.data(withJSONObject: objeto, options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed]) else {
            NSLog("[zen] não consegui converter %@ em JSON", nome)
            return
        }
        gravar(nome, dados)
    }

    static func gravarCodable<T: Encodable>(_ nome: String, _ valor: T) {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let dados = try? codificador.encode(valor) else { return }
        gravar(nome, dados)
    }

    /// Escrita atômica: nunca deixa meio arquivo se a luz cair.
    private static func gravar(_ nome: String, _ dados: Data) {
        do {
            try dados.write(to: caminho(nome), options: .atomic)
        } catch {
            NSLog("[zen] não consegui gravar %@: %@", nome, String(describing: error))
        }
    }

    static func anexarLinha(_ nome: String, _ linha: String) {
        let url = caminho(nome)
        let dados = Data((linha + "\n").utf8)
        if !FileManager.default.fileExists(atPath: url.path) {
            gravar(nome, dados)
            return
        }
        do {
            let arquivo = try FileHandle(forWritingTo: url)
            defer { try? arquivo.close() }
            _ = try arquivo.seekToEnd()
            try arquivo.write(contentsOf: dados)
        } catch {
            NSLog("[zen] não consegui anexar em %@: %@", nome, String(describing: error))
        }
    }
}
