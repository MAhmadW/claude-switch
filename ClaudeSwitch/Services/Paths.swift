import Foundation

/// Every location Claude Switch reads or writes.
///
/// The shell scripts in Resources/shim build the same paths on their own, so
/// the two sides must agree. The layout is:
///
///     ~/.claude-switch/
///       bin/claude            the shim
///       bin/claude-switch     the CLI
///       active                name of the active profile
///       profiles/<name>/      one Claude Code config directory per account
enum Paths {
    /// The user's home directory, without a trailing slash. The HOME variable
    /// wins so that tests can point the app at a throwaway home.
    static var home: String {
        if let home = ProcessInfo.processInfo.environment["HOME"], !home.isEmpty {
            return strippingTrailingSlashes(home)
        }
        return strippingTrailingSlashes(NSHomeDirectory())
    }

    static var homeURL: URL { URL(fileURLWithPath: home, isDirectory: true) }

    /// The Claude Switch folder. CLAUDE_SWITCH_HOME overrides it, exactly as
    /// it does for the shim.
    static var rootPath: String {
        if let custom = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_HOME"], !custom.isEmpty {
            return strippingTrailingSlashes(custom)
        }
        return home + "/.claude-switch"
    }

    static var root: URL { URL(fileURLWithPath: rootPath, isDirectory: true) }
    static var bin: URL { root.appendingPathComponent("bin", isDirectory: true) }
    static var shim: URL { bin.appendingPathComponent("claude", isDirectory: false) }
    static var cli: URL { bin.appendingPathComponent("claude-switch", isDirectory: false) }
    static var activeFile: URL { root.appendingPathComponent("active", isDirectory: false) }
    static var profiles: URL { root.appendingPathComponent("profiles", isDirectory: true) }

    /// The value of CLAUDE_CONFIG_DIR for a named profile.
    ///
    /// Claude Code turns this exact string into the name of the profile's
    /// Keychain entry. If it ever came out differently, even by a trailing
    /// slash, Claude Code would look for a different entry and the profile
    /// would appear logged out. So it is built in one place, as plain text.
    static func configDirString(for name: String) -> String {
        rootPath + "/profiles/" + name
    }

    static func profileDir(_ name: String) -> URL {
        URL(fileURLWithPath: configDirString(for: name), isDirectory: true)
    }

    // The stock Claude Code login, used by the "default" profile.
    static var defaultConfigDir: URL { homeURL.appendingPathComponent(".claude", isDirectory: true) }
    static var defaultConfigJSON: URL { homeURL.appendingPathComponent(".claude.json", isDirectory: false) }

    static var zshrc: URL { homeURL.appendingPathComponent(".zshrc", isDirectory: false) }

    /// The shim's folder as it is written into ~/.zshrc: relative to $HOME
    /// when it lives there, so the line still works if the home folder moves.
    static var binForShell: String {
        let root = rootPath
        if root.hasPrefix(home + "/") {
            return "$HOME" + root.dropFirst(home.count) + "/bin"
        }
        return root + "/bin"
    }

    private static func strippingTrailingSlashes(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}

/// The rule for profile names. The shim and the CLI apply the same rule in
/// their `valid_name` function.
enum ProfileName {
    static let maxLength = 32
    /// "default" always means the stock ~/.claude login.
    static let reserved: Set<String> = ["default"]

    enum Problem: Equatable {
        case empty, tooLong, badStart, badCharacters, reserved, exists

        var message: String {
            switch self {
            case .empty: return "Enter a name."
            case .tooLong: return "Use at most \(ProfileName.maxLength) characters."
            case .badStart: return "Start with a letter or digit."
            case .badCharacters: return "Use only letters, digits, dot, underscore and hyphen."
            case .reserved: return "That name is reserved."
            case .exists: return "A profile with that name already exists."
            }
        }
    }

    /// Returns what is wrong with a name, or nil if it can be used.
    static func validate(_ name: String, existing: Set<String> = []) -> Problem? {
        if name.isEmpty { return .empty }
        if name.count > maxLength { return .tooLong }
        guard let first = name.unicodeScalars.first, isASCIILetterOrDigit(first) else { return .badStart }
        for scalar in name.unicodeScalars
        where !(isASCIILetterOrDigit(scalar) || scalar == "." || scalar == "_" || scalar == "-") {
            return .badCharacters
        }
        if reserved.contains(name) { return .reserved }
        if existing.contains(name) { return .exists }
        return nil
    }

    private static func isASCIILetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 48...57, 65...90, 97...122: return true
        default: return false
        }
    }
}
