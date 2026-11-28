import AppKit
import Foundation

/// Opens Terminal windows that run a command for a profile.
///
/// Logging in needs a browser round trip and sometimes a pasted code, so it
/// always happens in a real terminal, run by Claude Code itself. The app
/// never sees a credential.
enum TerminalLauncher {
    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    /// Wraps text in single quotes so the shell takes it literally.
    static func shellQuote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The shell line that logs a profile in.
    ///
    /// It names the real binary when the app knows where it is, so login works
    /// even before the shim is installed. Both variables are set, the same way
    /// the `claude-switch` CLI does it.
    static func loginCommand(for profile: Profile, claude: URL?) -> String {
        let binary = claude.map { shellQuote($0.path) } ?? "claude"
        var steps = ["clear", "echo " + shellQuote("Logging in to Claude Code profile: \(profile.title)")]
        if let directory = profile.configDirString {
            steps.append("CLAUDE_CONFIG_DIR=\(shellQuote(directory)) CLAUDE_SWITCH_PROFILE=\(shellQuote(profile.name)) \(binary) auth login")
        } else {
            steps.append("\(binary) auth login")
        }
        return steps.joined(separator: "; ")
    }

    /// The shell line that pins a new terminal window to a profile: every
    /// `claude` started in that window uses it, whatever the active profile is.
    static func pinnedShellCommand(for profile: Profile) -> String {
        [
            "export CLAUDE_SWITCH_PROFILE=" + shellQuote(profile.name),
            "clear",
            "echo " + shellQuote("This window uses the Claude Code profile \"\(profile.title)\". Run claude here."),
        ].joined(separator: "; ")
    }

    /// The AppleScript that asks Terminal to run a shell line in a new window.
    static func appleScript(running command: String) -> String {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
    }

    /// Opens a Terminal window and runs the shell line in it. The first time,
    /// macOS asks the user to let Claude Switch control Terminal.
    @MainActor
    static func run(_ command: String) throws {
        guard let script = NSAppleScript(source: appleScript(running: command)) else {
            throw Failure(message: "Could not prepare the Terminal command.")
        }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return }
        let number = error[NSAppleScript.errorNumber] as? Int ?? 0
        if number == -1743 {
            throw Failure(message: "macOS blocked Claude Switch from controlling Terminal. "
                + "Allow it in System Settings › Privacy & Security › Automation.")
        }
        throw Failure(message: error[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(number)")
    }
}
