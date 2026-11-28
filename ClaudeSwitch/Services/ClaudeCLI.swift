import Foundation

/// Finds and runs the real Claude Code binary.
///
/// The app always calls the real binary directly, never the shim, and says
/// which profile it means by setting CLAUDE_CONFIG_DIR itself.
enum ClaudeCLI {
    /// Text on the second line of the shim. A `claude` that starts with it is
    /// ours, not Claude Code.
    static let shimMarker = "claude-switch shim"

    // MARK: - What a new terminal window sees

    /// PATH as a new zsh window has it, or nil if zsh could not be asked.
    static func shellPATH() async -> String? {
        await zsh("printf '%s' \"$PATH\"")
    }

    /// What `claude` resolves to in a new zsh window. This can be the shim.
    static func shellResolvedClaude() async -> String? {
        await zsh("command -v claude")
    }

    /// Runs a command the way a terminal window would see it. `zsh -l -c`
    /// reads the login files but not ~/.zshrc, so that file is sourced by hand.
    private static func zsh(_ command: String) async -> String? {
        let script = "source \"$HOME/.zshrc\" >/dev/null 2>&1; " + command
        guard let result = try? await ProcessRunner.run(URL(fileURLWithPath: "/bin/zsh"), ["-l", "-c", script], timeout: 15),
              result.status == 0 else { return nil }
        let output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return output.isEmpty ? nil : output
    }

    // MARK: - Finding the real binary

    static func isShim(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 256)) ?? Data()
        return String(decoding: head, as: UTF8.self).contains(shimMarker)
    }

    /// The first executable `claude` that is not the shim: first along the
    /// given PATH, then in the usual install locations.
    static func realBinary(searchPATH: String?) -> URL? {
        var directories = (searchPATH ?? "").split(separator: ":").map(String.init)
        directories += [
            Paths.home + "/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            Paths.home + "/.npm-global/bin",
        ]
        let fileManager = FileManager.default
        for directory in directories where !directory.isEmpty {
            let candidate = URL(fileURLWithPath: directory, isDirectory: true)
                .appendingPathComponent("claude", isDirectory: false)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
                  !isDirectory.boolValue,
                  fileManager.isExecutableFile(atPath: candidate.path),
                  !isShim(candidate) else { continue }
            return candidate
        }
        return nil
    }

    // MARK: - Running it

    /// The environment for a `claude` run on behalf of a profile, or for no
    /// profile in particular when `profile` is nil.
    static func environment(for profile: Profile?) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["CLAUDE_SWITCH_DEBUG"] = nil
        // Assigning nil removes the key, which is what the default profile needs.
        environment["CLAUDE_CONFIG_DIR"] = profile?.configDirString
        environment["CLAUDE_SWITCH_PROFILE"] = profile?.name
        if (environment["HOME"] ?? "").isEmpty { environment["HOME"] = Paths.home }
        if (environment["PATH"] ?? "").isEmpty { environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin" }
        return environment
    }

    /// For example "2.1.331 (Claude Code)".
    static func version(binary: URL) async -> String? {
        guard let result = try? await ProcessRunner.run(binary, ["--version"], environment: environment(for: nil)) else {
            return nil
        }
        let line = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? nil : line
    }

    /// Asks Claude Code whether the profile is logged in. Claude Code exits
    /// with status 1 when it is not, but still prints the JSON.
    static func authStatus(binary: URL, profile: Profile) async -> AuthStatus? {
        guard let result = try? await ProcessRunner.run(binary, ["auth", "status", "--json"],
                                                        environment: environment(for: profile), timeout: 30),
              let open = result.stdout.firstIndex(of: "{"),
              let close = result.stdout.lastIndex(of: "}") else { return nil }
        let json = String(result.stdout[open...close])
        return try? JSONDecoder().decode(AuthStatus.self, from: Data(json.utf8))
    }

    /// Logs a profile out. Claude Code deletes its own Keychain entry as part
    /// of this, so the app never has to touch the Keychain.
    static func logout(binary: URL, profile: Profile) async throws -> ProcessResult {
        try await ProcessRunner.run(binary, ["auth", "logout"], environment: environment(for: profile), timeout: 30)
    }
}
