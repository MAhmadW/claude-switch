import Foundation

/// Lets the app's own binary be used from a terminal:
///
///     ClaudeSwitch.app/Contents/MacOS/ClaudeSwitch --doctor
///
/// When one of these flags is present the app does that one job, prints the
/// result and exits, without ever showing its menu bar item. It is how the
/// installer is tested, and a way to set things up from a script.
enum HeadlessCommands {
    static let usage = """
    usage: ClaudeSwitch [--doctor | --status | --install | --uninstall | --purge | --help]

      --doctor     check the installation and print the result
      --status     list profiles and whether each one is logged in
      --install    install the shim and the PATH entry in ~/.zshrc
      --uninstall  remove the shim and the PATH entry; profiles are kept
      --purge      uninstall, then log out of every profile and delete it for good
      --help       show this text

    For development:
      --render-icon <file.png>   write an enlarged preview of the menu bar picture
    """

    /// Call first thing at launch. Returns at once when no flag was given.
    static func runIfRequested() {
        let arguments = CommandLine.arguments.dropFirst()
        // Only double-dash flags count. macOS and Xcode pass single-dash
        // arguments of their own to apps, and those must not be mistaken.
        guard let flag = arguments.first(where: { $0.hasPrefix("--") || $0 == "-h" }) else { return }

        Task.detached {
            exit(await run(flag))
        }
        // Park the main thread while still serving the main queue. The work
        // above needs the main actor, so blocking here would deadlock it.
        dispatchMain()
    }

    private static func run(_ flag: String) async -> Int32 {
        switch flag {
        case "--doctor":
            return await printDoctor()

        case "--status":
            return await printStatus()

        case "--install":
            do {
                try ShimInstaller.installAll()
            } catch {
                print("error: \(error.localizedDescription)")
                return 1
            }
            print("Installed. Open a new terminal window to start using it.\n")
            _ = await printDoctor()
            return 0

        case "--uninstall", "--purge":
            let purge = flag == "--purge"
            let store = await MainActor.run { ProfileStore() }
            // The app moves removed profiles to the Trash. A scripted purge
            // deletes them outright, as its name says.
            guard await store.uninstall(removeProfiles: purge, permanently: true) else {
                let message = await MainActor.run { store.lastError ?? "unknown error" }
                print("error: \(message)")
                return 1
            }
            print(purge ? "Uninstalled, and removed every profile." : "Uninstalled. Profiles were kept.")
            return 0

        case "--render-icon":
            let arguments = CommandLine.arguments
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
                print("usage: ClaudeSwitch --render-icon <file.png>")
                return 2
            }
            guard let png = await MainActor.run(body: { MenuBarIcon.previewPNG(scale: 12) }) else {
                print("error: could not draw the picture")
                return 1
            }
            do {
                try png.write(to: URL(fileURLWithPath: arguments[index + 1]))
            } catch {
                print("error: \(error.localizedDescription)")
                return 1
            }
            print("wrote \(arguments[index + 1])")
            return 0

        case "--help", "-h":
            print(usage)
            return 0

        default:
            print("unknown option: \(flag)\n\n\(usage)")
            return 2
        }
    }

    /// Prints the setup checks. The exit code says whether anything is wrong.
    private static func printDoctor() async -> Int32 {
        let report = await ShimInstaller.doctor()
        for check in report.checks {
            print("\(symbol(for: check.state))  \(check.title)")
            print("    \(check.detail)")
        }
        print("\n\(report.summary)")
        return report.hasErrors ? 1 : 0
    }

    private static func printStatus() async -> Int32 {
        let store = await MainActor.run { ProfileStore() }
        await store.refreshStatuses(force: true)
        let lines: [String] = await MainActor.run {
            var lines = ["active: \(store.activeName)", "folder: \(Paths.rootPath)", ""]
            for profile in store.profiles {
                let mark = profile.name == store.activeName ? "*" : " "
                let name = profile.name.padding(toLength: 24, withPad: " ", startingAt: 0)
                let plan = store.planLabel(for: profile).map { " [\($0)]" } ?? ""
                lines.append("\(mark) \(name) \(store.subtitle(for: profile))\(plan)")
            }
            if store.realBinary == nil { lines.append("\nClaude Code was not found, so login status could not be checked.") }
            return lines
        }
        lines.forEach { print($0) }
        return 0
    }

    private static func symbol(for state: DoctorCheck.State) -> String {
        switch state {
        case .ok: return "ok"
        case .warning: return "!!"
        case .error: return "xx"
        }
    }
}
