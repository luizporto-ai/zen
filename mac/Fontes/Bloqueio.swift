// Tranca e destranca pelo ajudante root, o MESMO script python do Linux.
// No Mac ele mora em /Library/PrivilegedHelperTools e uma regra do sudo (instalada pelo instalar.sh)
// libera só ele, sem senha, só pra quem instalou. O ajudante é quem manda: valida domínio, ignora os
// que mantêm o sistema seguro e só aceita "off" 55 s depois de um "pedir-off".
import Foundation

enum Bloqueio {
    static let ajudante = "/Library/PrivilegedHelperTools/zen-hosts"

    struct Falha: Error, CustomStringConvertible {
        let description: String
    }

    /// Roda o ajudante fora da tela principal e devolve o resultado na principal.
    static func rodar(_ args: [String], root: Bool = true, fim: @escaping (Result<String, Falha>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let resultado = rodarAgora(args, root: root)
            DispatchQueue.main.async { fim(resultado) }
        }
    }

    static func rodarAgora(_ args: [String], root: Bool) -> Result<String, Falha> {
        guard FileManager.default.isExecutableFile(atPath: ajudante) else {
            return .failure(Falha(description: "O ajudante não está instalado. Rode ./instalar.sh de novo."))
        }
        let p = Process()
        // -n: nunca pede senha (sem a regra, falha na hora em vez de travar esperando)
        p.executableURL = URL(fileURLWithPath: root ? "/usr/bin/sudo" : ajudante)
        p.arguments = root ? ["-n", ajudante] + args : args
        let saida = Pipe(), erro = Pipe()
        p.standardOutput = saida
        p.standardError = erro
        p.standardInput = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            return .failure(Falha(description: "Não consegui rodar o ajudante: \(error.localizedDescription)"))
        }
        let out = String(data: saida.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: erro.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        p.waitUntilExit()
        if p.terminationStatus == 0 { return .success(out.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let msg = err.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.contains("password is required") || msg.contains("a senha é necessária") || msg.contains("not allowed") {
            return .failure(Falha(description: "A regra do sudo do Zen não está instalada. Rode ./instalar.sh de novo."))
        }
        return .failure(Falha(description: msg.isEmpty ? "o ajudante falhou (\(p.terminationStatus))" : msg))
    }

    static func trancar(_ dominios: [String], fim: @escaping (Result<String, Falha>) -> Void) {
        rodar(["on"] + dominios, fim: fim)
    }

    static func pedirDesligar(fim: @escaping (Result<String, Falha>) -> Void) {
        rodar(["pedir-off"], fim: fim)
    }

    static func destrancar(fim: @escaping (Result<String, Falha>) -> Void) {
        rodar(["off"], fim: fim)
    }

    /// O motivo pra não bloquear (atualização, certificado, antivírus...) ou nil. Não precisa de root.
    static func protecao(_ dominio: String, fim: @escaping (String?) -> Void) {
        rodar(["checar", dominio], root: false) { r in
            guard case .success(let linha) = r, linha.hasPrefix("protegido ") else { return fim(nil) }
            fim(linha.split(separator: " ").dropFirst(2).joined(separator: " "))
        }
    }

    /// Ler o hosts não precisa de root.
    static func textoDoHosts() -> String {
        (try? String(contentsOfFile: "/etc/hosts", encoding: .utf8)) ?? ""
    }

    /// Firefox com DNS seguro (TRR) ligado lê o hosts uma vez só, quando liga: precisa reiniciar.
    static func firefoxComDNSSeguro() -> Bool {
        let perfis = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Firefox/Profiles")
        guard let pastas = try? FileManager.default.contentsOfDirectory(at: perfis, includingPropertiesForKeys: nil) else { return false }
        for pasta in pastas {
            guard let prefs = try? String(contentsOf: pasta.appendingPathComponent("prefs.js"), encoding: .utf8) else { continue }
            if prefs.contains("user_pref(\"network.trr.mode\", 2)") || prefs.contains("user_pref(\"network.trr.mode\", 3)") {
                return true
            }
        }
        return false
    }
}
