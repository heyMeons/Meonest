import CryptoKit
import Foundation

struct ActionMailStoredSecrets: Codable, Equatable, Sendable {
    var appPassword: String
    var aiAPIKey: String

    init(appPassword: String = "", aiAPIKey: String = "") {
        self.appPassword = appPassword
        self.aiAPIKey = aiAPIKey
    }

    private enum CodingKeys: String, CodingKey {
        case appPassword
        case aiAPIKey
        case geminiAPIKey
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.appPassword = try c.decodeIfPresent(String.self, forKey: .appPassword) ?? ""
        let newKey = try c.decodeIfPresent(String.self, forKey: .aiAPIKey) ?? ""
        let legacyKey = try c.decodeIfPresent(String.self, forKey: .geminiAPIKey) ?? ""
        self.aiAPIKey = newKey.isEmpty ? legacyKey : newKey
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(appPassword, forKey: .appPassword)
        try c.encode(aiAPIKey, forKey: .aiAPIKey)
    }
}

/// Owner-only (`0600`) AES-256-GCM encrypted secret vault inside `~/Library/Application Support/MeonBar/`.
/// Avoids plaintext storage in `UserDefaults` while eliminating macOS `SecurityAgent` `cdhash` Keychain modal prompts across rebuilds.
enum MeonActionMailVault {
    private static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MeonBar", isDirectory: true)
    }

    private static var keyFileURL: URL {
        appSupportDirectory.appendingPathComponent(".action-mail-vault-key")
    }

    private static var vaultFileURL: URL {
        appSupportDirectory.appendingPathComponent("action-mail-vault.bin")
    }

    static func load() -> ActionMailStoredSecrets {
        let fm = FileManager.default
        guard fm.fileExists(atPath: vaultFileURL.path),
              fm.fileExists(atPath: keyFileURL.path),
              let keyData = try? Data(contentsOf: keyFileURL),
              keyData.count == 32,
              let sealedData = try? Data(contentsOf: vaultFileURL) else {
            return ActionMailStoredSecrets()
        }
        let key = SymmetricKey(data: keyData)
        guard let box = try? AES.GCM.SealedBox(combined: sealedData),
              let clear = try? AES.GCM.open(box, using: key),
              let decoded = try? JSONDecoder().decode(ActionMailStoredSecrets.self, from: clear) else {
            return ActionMailStoredSecrets()
        }
        return decoded
    }

    static func save(_ secrets: ActionMailStoredSecrets) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)

        let key = try loadOrCreateKey()
        let clear = try JSONEncoder().encode(secrets)
        let box = try AES.GCM.seal(clear, using: key)
        guard let combined = box.combined else {
            throw NSError(domain: "MeonActionMailVault", code: 1, userInfo: [NSLocalizedDescriptionKey: "加密凭据封装失败"])
        }
        try combined.write(to: vaultFileURL, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: vaultFileURL.path)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: vaultFileURL)
    }

    private static func loadOrCreateKey() throws -> SymmetricKey {
        let fm = FileManager.default
        if fm.fileExists(atPath: keyFileURL.path),
           let existing = try? Data(contentsOf: keyFileURL),
           existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let newKey = SymmetricKey(size: .bits256)
        let rawKey = newKey.withUnsafeBytes { Data($0) }
        try rawKey.write(to: keyFileURL, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyFileURL.path)
        return newKey
    }
}
