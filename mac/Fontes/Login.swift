// "Iniciar com o Mac": um LaunchAgent em ~/Library/LaunchAgents, ligado com launchctl bootstrap.
// SMAppService não serve pra app com assinatura ad-hoc (dá "Operation not permitted").
// O mesmo arquivo é escrito pelo mac/instalar-mac.sh.
import Foundation

enum Login {
    static let rotulo = "br.app.flint.zen"

    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(rotulo).plist")
    }

    static var ativo: Bool { FileManager.default.fileExists(atPath: plist.path) }

    static func ligar() throws {
        guard let executavel = Bundle.main.executablePath else { throw CocoaError(.fileNoSuchFile) }
        let conteudo: [String: Any] = [
            "Label": rotulo,
            "ProgramArguments": [executavel],
            "RunAtLoad": true,
            // reabre se cair; "Sair" (saída 0) não reabre
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
        ]
        try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        let dados = try PropertyListSerialization.data(fromPropertyList: conteudo, format: .xml, options: 0)
        try dados.write(to: plist, options: .atomic)
        // não dá bootstrap daqui: iniciaria uma segunda cópia do app. Vale a partir do próximo login.
    }

    static func desligar() {
        try? FileManager.default.removeItem(at: plist)
    }
}
