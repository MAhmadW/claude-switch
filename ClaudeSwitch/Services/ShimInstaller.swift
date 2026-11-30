import Foundation

/// Puts the shim in place and takes it out again.
///
/// Installing means two things: copying the two scripts from the app bundle
/// into ~/.claude-switch/bin, and adding one PATH line to ~/.zshrc so that
/// folder is searched first. Uninstalling undoes both and leaves profiles
/// alone.
enum ShimInstaller {
    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    // MARK: - The two scripts

    /// A script shipped inside the app bundle (see Resources/shim).
    static func bundledScript(_ name: String) throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil),
              let data = try? Data(contentsOf: url) else {
            throw Failure(message: "The app is missing its \(name) script. Reinstall Claude Switch.")
        }
        return data
    }

    /// Reads "v1" from a script whose second line is "# claude-switch shim v1".
    static func headerVersion(of script: Data) -> String? {
        let head = String(decoding: script.prefix(512), as: UTF8.self)
        let lines = head.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count >= 2,
              let last = lines[1].split(separator: " ").last,
              last.hasPrefix("v") else { return nil }
        return String(last)
    }

    static func installedShimVersion() -> String? {
        (try? Data(contentsOf: Paths.shim)).flatMap(headerVersion(of:))
    }

    static func bundledShimVersion() -> String? {
        (try? bundledScript("claude")).flatMap(headerVersion(of:))
    }

    static func installScripts() throws {
        // Both are loaded before anything is created, so a damaged app bundle
        // leaves nothing half installed.
        let scripts = [
            (try bundledScript("claude"), Paths.shim),
            (try bundledScript("claude-switch"), Paths.cli),
        ]
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: Paths.bin, withIntermediateDirectories: true)
        for (script, destination) in scripts {
            try script.write(to: destination, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
        }
    }

    // MARK: - The block in ~/.zshrc

    static let blockBegin = "# >>> claude-switch >>>"
    static let blockEnd = "# <<< claude-switch <<<"

    /// The lines Claude Switch owns in ~/.zshrc. The markers make it possible
    /// to find them again and remove exactly what was added.
    static var block: String {
        "\(blockBegin)\nexport PATH=\"\(Paths.binForShell):$PATH\"\n\(blockEnd)\n"
    }

    enum BlockState: Hashable {
        /// The file has the block exactly as this app would write it.
        case current
        /// The markers are there but the lines between them differ, for
        /// example because they point at another folder.
        case outdated
        case missing
    }

    /// Where the block sits in the text, including the newline that ends it.
    private static func blockRange(in text: String) -> Range<String.Index>? {
        guard let begin = text.range(of: blockBegin),
              let end = text.range(of: blockEnd, range: begin.upperBound..<text.endIndex) else { return nil }
        var upper = end.upperBound
        if upper < text.endIndex, text[upper] == "\n" { upper = text.index(after: upper) }
        return begin.lowerBound..<upper
    }

    static func blockState(in text: String) -> BlockState {
        guard let range = blockRange(in: text) else { return .missing }
        let found = text[range].trimmingCharacters(in: .newlines)
        return found == block.trimmingCharacters(in: .newlines) ? .current : .outdated
    }

    /// The text without the block and without the blank line added before it.
    static func removingBlock(from text: String) -> String {
        guard let range = blockRange(in: text) else { return text }
        var lower = range.lowerBound
        if lower > text.startIndex {
            let before = text.index(before: lower)
            if text[before] == "\n", before > text.startIndex, text[text.index(before: before)] == "\n" {
                lower = before
            }
        }
        var result = text
        result.removeSubrange(lower..<range.upperBound)
        return result
    }

    /// The text with the current block at the end. An outdated block is
    /// dropped first. The block goes last so that it wins over any other line
    /// in the file that also puts something first on PATH.
    static func addingBlock(to text: String) -> String {
        if blockState(in: text) == .current { return text }
        var result = removingBlock(from: text)
        if !result.isEmpty {
            if !result.hasSuffix("\n") { result += "\n" }
            result += "\n"
        }
        return result + block
    }

    /// The state of the real ~/.zshrc. A missing or unreadable file counts as
    /// having no block.
    static func zshrcBlockState() -> BlockState {
        guard let text = try? readZshrc() else { return .missing }
        return blockState(in: text)
    }

    static func ensureZshrcBlock() throws {
        let current = try readZshrc() ?? ""
        let updated = addingBlock(to: current)
        if updated != current { try writeZshrc(updated) }
    }

    static func removeZshrcBlock() throws {
        guard let current = try readZshrc() else { return }
        let updated = removingBlock(from: current)
        if updated != current { try writeZshrc(updated) }
    }

    /// The file's text, or nil when there is no ~/.zshrc. Stops if the file is
    /// not UTF-8 text, because rewriting it could then damage it.
    private static func readZshrc() throws -> String? {
        guard FileManager.default.fileExists(atPath: Paths.zshrc.path) else { return nil }
        let data = try Data(contentsOf: Paths.zshrc)
        guard let text = String(data: data, encoding: .utf8) else {
            // Worded to fit both installing and uninstalling.
            throw Failure(message: "~/.zshrc is not plain UTF-8 text, so Claude Switch left it alone. "
                + "The line it manages there is: export PATH=\"\(Paths.binForShell):$PATH\"")
        }
        return text
    }

    /// Replaces the file in one step, so it is never left half written.
    /// A ~/.zshrc that is a symlink into a dotfiles folder stays a symlink:
    /// the file it points to is the one replaced. Permissions are kept.
    private static func writeZshrc(_ text: String) throws {
        let fileManager = FileManager.default
        let target = Paths.zshrc.resolvingSymlinksInPath()
        let permissions = (try? fileManager.attributesOfItem(atPath: target.path))?[.posixPermissions]
        try Data(text.utf8).write(to: target, options: .atomic)
        if let permissions {
            try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
        }
    }

    // MARK: - Install and uninstall

    static func installAll() throws {
        try installScripts()
        try ensureZshrcBlock()
    }

    /// Removes the scripts and the PATH block. Profiles and their logins stay.
    static func uninstall() throws {
        // The scripts go first, so they are removed even when ~/.zshrc turns
        // out to be unreadable and its block has to stay.
        try? FileManager.default.removeItem(at: Paths.bin)
        try removeZshrcBlock()
    }

    // MARK: - Setup checks

    /// Checks every link in the chain from "scripts are on disk" to "a new
    /// terminal window really runs claude through the shim".
    static func doctor() async -> DoctorReport {
        var checks: [DoctorCheck] = []

        // 1. The shim file.
        let bundled = bundledShimVersion()
        let installed = installedShimVersion()
        if let installed {
            if let bundled, bundled != installed {
                checks.append(DoctorCheck(id: "shim", title: "Shim update available",
                                          detail: "Installed \(installed), this app ships \(bundled). Repair to update.",
                                          state: .warning))
            } else {
                checks.append(DoctorCheck(id: "shim", title: "Shim installed", detail: Paths.shim.path, state: .ok))
            }
        } else {
            checks.append(DoctorCheck(id: "shim", title: "Shim not installed",
                                      detail: "Expected at \(Paths.shim.path).", state: .error))
        }

        // 2. The companion CLI. Optional, so its absence is only a warning.
        if FileManager.default.isExecutableFile(atPath: Paths.cli.path) {
            checks.append(DoctorCheck(id: "cli", title: "Command line tool installed", detail: Paths.cli.path, state: .ok))
        } else {
            checks.append(DoctorCheck(id: "cli", title: "Command line tool missing",
                                      detail: "The optional claude-switch command. Repair adds it.", state: .warning))
        }

        // 3. The PATH line in ~/.zshrc.
        let blockState = zshrcBlockState()
        switch blockState {
        case .current:
            checks.append(DoctorCheck(id: "zshrc", title: "Shell configured",
                                      detail: "~/.zshrc puts \(Paths.binForShell) first on PATH.", state: .ok))
        case .outdated:
            checks.append(DoctorCheck(id: "zshrc", title: "Shell entry is out of date",
                                      detail: "~/.zshrc has a Claude Switch block that points somewhere else. Repair replaces it.",
                                      state: .error))
        case .missing:
            checks.append(DoctorCheck(id: "zshrc", title: "Shell not configured",
                                      detail: "~/.zshrc has no PATH entry for the shim.", state: .error))
        }

        // 4. Only zsh is set up automatically.
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? ""
        if shell.hasSuffix("/zsh") {
            checks.append(DoctorCheck(id: "shell", title: "Login shell is zsh", detail: shell, state: .ok))
        } else {
            checks.append(DoctorCheck(id: "shell", title: "Login shell isn't zsh",
                                      detail: "Only ~/.zshrc is set up automatically. Put \(Paths.binForShell) first on PATH in your shell's own startup file.",
                                      state: .warning))
        }

        // 5. The end-to-end test: what does a new terminal window run?
        let shimPath = Paths.shim.resolvingSymlinksInPath().path
        if let resolved = await ClaudeCLI.shellResolvedClaude() {
            if URL(fileURLWithPath: resolved).resolvingSymlinksInPath().path == shimPath {
                checks.append(DoctorCheck(id: "resolve", title: "Terminal uses the shim",
                                          detail: "A new zsh window resolves claude to \(resolved).", state: .ok))
            } else if installed == nil || blockState != .current {
                checks.append(DoctorCheck(id: "resolve", title: "Terminal doesn't use the shim yet",
                                          detail: "claude resolves to \(resolved). Install or repair, then open a new terminal.",
                                          state: .error))
            } else {
                checks.append(DoctorCheck(id: "resolve", title: "Terminal doesn't use the shim",
                                          detail: "claude resolves to \(resolved). Something later in ~/.zshrc reorders PATH.",
                                          state: .error))
            }
        } else {
            checks.append(DoctorCheck(id: "resolve", title: "Terminal can't find claude",
                                      detail: "A zsh login shell found no claude on PATH.", state: .error))
        }

        // 6. Claude Code itself.
        let real = ClaudeCLI.realBinary(searchPATH: await ClaudeCLI.shellPATH())
        if let real {
            let version = await ClaudeCLI.version(binary: real)?.replacingOccurrences(of: " (Claude Code)", with: "")
            checks.append(DoctorCheck(id: "real", title: version.map { "Claude Code \($0)" } ?? "Claude Code found",
                                      detail: real.path, state: .ok))
        } else {
            checks.append(DoctorCheck(id: "real", title: "Claude Code not found",
                                      detail: "Looked on PATH, in ~/.local/bin, /opt/homebrew/bin and /usr/local/bin.",
                                      state: .error))
        }

        return DoctorReport(checks: checks, realBinary: real, checkedAt: Date())
    }
}
