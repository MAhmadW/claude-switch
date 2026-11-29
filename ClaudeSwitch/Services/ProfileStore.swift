import Foundation
import Observation

/// Everything the menu bar panel shows, and every change it can make.
///
/// The store reads the profiles from disk, knows which one is active, and
/// asks Claude Code about login status in the background. Views observe it;
/// they never touch the file system or run commands themselves.
@MainActor
@Observable
final class ProfileStore {
    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    enum LoginState { case loggedIn, loggedOut, unknown }

    /// The default profile first, then named profiles in alphabetical order.
    private(set) var profiles: [Profile] = []
    private(set) var activeName = Profile.defaultName
    /// What `claude auth status` last said, by profile name.
    private(set) var statuses: [String: AuthStatus] = [:]
    /// Whether a Keychain entry exists, by profile name.
    private(set) var keychain: [String: KeychainProbe.Presence] = [:]
    private(set) var realBinary: URL?
    private(set) var doctor: DoctorReport?
    private(set) var isRefreshing = false
    private(set) var isRunningDoctor = false
    /// The latest problem worth showing to the user.
    var lastError: String?

    @ObservationIgnored private var watcher: DirectoryWatcher?
    @ObservationIgnored private var lastStatusRefresh = Date.distantPast

    init() {
        watcher = DirectoryWatcher { [weak self] in self?.reload() }
        reload()
    }

    // MARK: - What the views show

    var activeTitle: String {
        profiles.first { $0.name == activeName }?.title ?? "Default"
    }

    var profileNames: Set<String> { Set(profiles.map(\.name)) }

    /// Claude Code's own answer wins. Until it arrives, the Keychain decides.
    /// The account details in `.claude.json` are never taken as proof.
    func loginState(of profile: Profile) -> LoginState {
        if let status = statuses[profile.name] { return status.loggedIn ? .loggedIn : .loggedOut }
        switch keychain[profile.name] {
        case .present: return .loggedIn
        case .absent: return .loggedOut
        case .unknown, nil: return .unknown
        }
    }

    func isLoggedIn(_ profile: Profile) -> Bool {
        loginState(of: profile) == .loggedIn
    }

    /// The line under a profile's name: its account, or its login state.
    func subtitle(for profile: Profile) -> String {
        switch loginState(of: profile) {
        case .unknown: return "Checking…"
        case .loggedOut: return "Not logged in"
        case .loggedIn:
            let email = statuses[profile.name]?.email ?? profile.account?.emailAddress
            guard let email, !email.isEmpty else { return "Logged in" }
            let organization = statuses[profile.name]?.orgName ?? profile.account?.organizationName
            if let organization, !organization.isEmpty, organization != email {
                return "\(email) · \(organization)"
            }
            return email
        }
    }

    /// The subscription, capitalised for a badge: "Max", "Team".
    func planLabel(for profile: Profile) -> String? {
        guard isLoggedIn(profile), let plan = statuses[profile.name]?.subscriptionType, !plan.isEmpty else {
            return nil
        }
        return plan.prefix(1).uppercased() + plan.dropFirst()
    }

    // MARK: - Reading from disk

    /// Re-reads the profiles and the active file, then watches them for
    /// changes made elsewhere, such as by the `claude-switch` CLI.
    func reload() {
        let fileManager = FileManager.default
        let entries = (try? fileManager.contentsOfDirectory(atPath: Paths.profiles.path)) ?? []
        let names = entries.filter { name in
            var isDirectory: ObjCBool = false
            return ProfileName.validate(name) == nil
                && fileManager.fileExists(atPath: Paths.configDirString(for: name), isDirectory: &isDirectory)
                && isDirectory.boolValue
        }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

        // Assigning only on a real change keeps the views from redrawing
        // every time the watcher fires.
        let loaded = ([Profile.defaultName] + names).map(Profile.load(name:))
        if loaded != profiles { profiles = loaded }
        let active = readActive(among: Set(loaded.map(\.name)))
        if active != activeName { activeName = active }

        watcher?.watch([Paths.root, Paths.profiles, Paths.defaultConfigJSON]
            + loaded.filter { !$0.isDefault }.map(\.configDir))
    }

    /// Follows the shim's rule: an unknown name in the file means default.
    private func readActive(among names: Set<String>) -> String {
        guard let text = try? String(contentsOf: Paths.activeFile, encoding: .utf8) else {
            return Profile.defaultName
        }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return names.contains(name) ? name : Profile.defaultName
    }

    // MARK: - Switching and managing profiles

    func setActive(_ name: String) {
        guard profileNames.contains(name) else { return }
        do {
            try FileManager.default.createDirectory(at: Paths.root, withIntermediateDirectories: true)
            // An atomic write swaps the file in one step, so a `claude`
            // starting at the same moment never reads half a name.
            try Data((name + "\n").utf8).write(to: Paths.activeFile, options: .atomic)
            activeName = name
        } catch {
            lastError = "Could not switch profile: \(error.localizedDescription)"
        }
    }

    /// Creates an empty profile folder. Logging in is a separate step.
    @discardableResult
    func createProfile(named input: String) throws -> Profile {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = ProfileName.validate(name, existing: profileNames) {
            throw Failure(message: problem.message)
        }
        try FileManager.default.createDirectory(at: Paths.profileDir(name), withIntermediateDirectories: true)
        reload()
        return Profile.load(name: name)
    }

    func logout(_ profile: Profile) async {
        guard !profile.isDefault else { return }
        guard let binary = await claudeBinary() else {
            lastError = "Could not find Claude Code. Open Setup to check the installation."
            return
        }
        if let result = try? await ClaudeCLI.logout(binary: binary, profile: profile), result.status != 0 {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if !detail.isEmpty { lastError = detail }
        }
        statuses[profile.name] = nil
        keychain[profile.name] = nil
        await refreshStatuses(force: true)
    }

    /// Logs the profile out, so Claude Code deletes its own Keychain entry,
    /// then removes the folder: to the Trash, or for good when `permanently`.
    func removeProfile(_ profile: Profile, permanently: Bool = false) async {
        guard !profile.isDefault else { return }
        if let binary = await claudeBinary() {
            _ = try? await ClaudeCLI.logout(binary: binary, profile: profile)
        }
        do {
            if permanently {
                try FileManager.default.removeItem(at: profile.configDir)
            } else {
                try FileManager.default.trashItem(at: profile.configDir, resultingItemURL: nil)
            }
        } catch {
            lastError = "Could not remove \(profile.name): \(error.localizedDescription)"
            reload()
            return
        }
        statuses[profile.name] = nil
        keychain[profile.name] = nil
        if activeName == profile.name { setActive(Profile.defaultName) }
        reload()
    }

    // MARK: - Login status

    private func claudeBinary() async -> URL? {
        if let realBinary { return realBinary }
        realBinary = ClaudeCLI.realBinary(searchPATH: await ClaudeCLI.shellPATH())
        return realBinary
    }

    /// Updates the login state of every profile. Unless forced, it runs at
    /// most once a minute, because each profile costs one `claude` process.
    func refreshStatuses(force: Bool = false) async {
        guard !isRefreshing else { return }
        guard force || Date().timeIntervalSince(lastStatusRefresh) > 60 else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        lastStatusRefresh = Date()
        let snapshot = profiles

        // First the quick check, which needs no claude process.
        for profile in snapshot {
            keychain[profile.name] = await KeychainProbe.presence(of: profile)
        }
        // Then the authoritative one: ask Claude Code itself.
        guard let binary = await claudeBinary() else { return }
        for profile in snapshot {
            if let status = await ClaudeCLI.authStatus(binary: binary, profile: profile) {
                statuses[profile.name] = status
            }
        }
        reload()
    }

    // MARK: - Setup

    func runDoctor() async {
        guard !isRunningDoctor else { return }
        isRunningDoctor = true
        defer { isRunningDoctor = false }
        let report = await ShimInstaller.doctor()
        doctor = report
        if let binary = report.realBinary { realBinary = binary }
    }

    func installShim() async {
        do {
            try ShimInstaller.installAll()
        } catch {
            lastError = error.localizedDescription
        }
        reload()
        await runDoctor()
    }

    /// Removes the shim, its PATH entry and the login item. With
    /// `removeProfiles` it also logs out and removes every named profile,
    /// leaving only the stock ~/.claude login. Returns false if anything
    /// failed; `lastError` then says what.
    @discardableResult
    func uninstall(removeProfiles: Bool, permanently: Bool = false) async -> Bool {
        lastError = nil
        let fileManager = FileManager.default
        if removeProfiles {
            for profile in profiles where !profile.isDefault {
                await removeProfile(profile, permanently: permanently)
            }
            try? fileManager.removeItem(at: Paths.activeFile)
        }
        do {
            try ShimInstaller.uninstall()
        } catch {
            lastError = error.localizedDescription
        }
        // The login item belongs to the real user account. A run against a
        // throwaway home, as the tests do, must leave it alone.
        if Paths.home == NSHomeDirectory() {
            try? LaunchAtLogin.set(false)
        }
        if removeProfiles {
            for folder in [Paths.profiles, Paths.root] {
                if let contents = try? fileManager.contentsOfDirectory(atPath: folder.path), contents.isEmpty {
                    try? fileManager.removeItem(at: folder)
                }
            }
        }
        reload()
        await runDoctor()
        return lastError == nil
    }
}
