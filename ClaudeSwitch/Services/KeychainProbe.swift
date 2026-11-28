import CryptoKit
import Foundation

/// Tells whether Claude Code has stored a login for a profile, without ever
/// reading the login itself.
///
/// Claude Code keeps each login in the Keychain under a service name it
/// derives from the config directory:
///
///     Claude Code-credentials                      the stock ~/.claude login
///     Claude Code-credentials-<8 hex characters>   any CLAUDE_CONFIG_DIR
///
/// where the hex characters start the SHA-256 of the directory path. Asking
/// the Keychain whether such an entry exists reads only its attributes, so
/// macOS shows no permission dialog.
///
/// This naming is Claude Code's own behaviour, checked against 2.1.331. If it
/// changes, the probe reports `absent` or `unknown`; logins keep working,
/// because Claude Code does all the storing and reading itself.
enum KeychainProbe {
    enum Presence: Hashable { case present, absent, unknown }

    static func serviceName(configDir: String?) -> String {
        guard let configDir else { return "Claude Code-credentials" }
        let normalized = configDir.precomposedStringWithCanonicalMapping
        let digest = SHA256.hash(data: Data(normalized.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "Claude Code-credentials-" + hex.prefix(8)
    }

    /// The account name Claude Code files its entries under: the user name,
    /// or a fixed fallback when the name has unusual characters.
    static var accountName: String {
        let user = ProcessInfo.processInfo.environment["USER"] ?? NSUserName()
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let isPlain = !user.isEmpty && user.unicodeScalars.allSatisfy(allowed.contains)
        return isPlain ? user : "claude-code-user"
    }

    static func presence(of profile: Profile) async -> Presence {
        let service = serviceName(configDir: profile.configDirString)
        // Without -w or -g, `security` prints attributes only and exits 44
        // when there is no such entry.
        let result = try? await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/security"),
                                                  ["find-generic-password", "-a", accountName, "-s", service],
                                                  timeout: 10)
        switch result?.status {
        case 0: return .present
        case 44: return .absent
        default: return .unknown
        }
    }
}
