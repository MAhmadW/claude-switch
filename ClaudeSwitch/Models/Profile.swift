import Foundation

/// The account details Claude Code records under `oauthAccount` in a config
/// directory's `.claude.json`. This is plain metadata: the credential itself
/// lives in the Keychain and is never read by this app.
struct AccountInfo: Decodable, Hashable {
    var emailAddress: String?
    var organizationName: String?
}

/// One Claude Code account as Claude Switch sees it: either the stock login in
/// ~/.claude, called "default", or a named profile with its own directory.
struct Profile: Identifiable, Hashable {
    static let defaultName = "default"

    let name: String
    /// What `.claude.json` says about the account. It is a hint for display,
    /// not proof of a login; `AuthStatus` is the authority.
    var account: AccountInfo?

    var id: String { name }
    var isDefault: Bool { name == Profile.defaultName }
    var title: String { isDefault ? "Default" : name }

    /// ~/.claude for the default profile, ~/.claude-switch/profiles/<name> otherwise.
    var configDir: URL {
        isDefault ? Paths.defaultConfigDir : Paths.profileDir(name)
    }

    /// Claude Code keeps `.claude.json` next to ~/.claude for the stock login,
    /// but inside the directory when CLAUDE_CONFIG_DIR is set.
    var configJSON: URL {
        isDefault
            ? Paths.defaultConfigJSON
            : configDir.appendingPathComponent(".claude.json", isDirectory: false)
    }

    /// The CLAUDE_CONFIG_DIR value for this profile. The default profile has
    /// none: it runs Claude Code with the variable unset.
    var configDirString: String? {
        isDefault ? nil : Paths.configDirString(for: name)
    }

    /// Builds a profile by name and reads its account details from disk.
    static func load(name: String) -> Profile {
        var profile = Profile(name: name, account: nil)
        profile.account = readAccount(from: profile.configJSON)
        return profile
    }

    static func readAccount(from url: URL) -> AccountInfo? {
        struct ConfigFile: Decodable { var oauthAccount: AccountInfo? }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONDecoder().decode(ConfigFile.self, from: data))?.oauthAccount
    }
}

/// The part of `claude auth status --json` that the app uses.
struct AuthStatus: Decodable, Hashable {
    var loggedIn: Bool
    var email: String?
    var orgName: String?
    var subscriptionType: String?
}
