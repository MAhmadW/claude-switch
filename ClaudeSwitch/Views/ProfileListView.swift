import AppKit
import SwiftUI

/// The screen the panel opens on: every profile, with the active one checked.
/// Clicking a profile makes it active.
struct ProfileListView: View {
    @Environment(ProfileStore.self) private var store
    @Binding var screen: Screen
    /// A problem from an action started here, such as Terminal refusing to open.
    @State private var actionError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()

            VStack(spacing: 2) {
                ForEach(store.profiles) { profile in
                    ProfileRowView(
                        profile: profile,
                        isActive: profile.name == store.activeName,
                        loginState: store.loginState(of: profile),
                        subtitle: store.subtitle(for: profile),
                        plan: store.planLabel(for: profile),
                        onSelect: { store.setActive(profile.name) },
                        onAction: { perform($0, on: profile) })
                }
            }
            .padding(.vertical, 6)
            Divider()

            Button { screen = .add } label: {
                Label("Add Profile…", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.pill(.normal, shape: .rounded))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            if let message = actionError ?? store.lastError {
                Divider()
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }

            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Code account").font(.headline)
                Text("Active: \(store.activeTitle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small).frame(width: 38, height: 24)
            } else {
                IconButton(systemImage: "arrow.clockwise", help: "Refresh") {
                    actionError = nil
                    store.lastError = nil
                    Task { await store.refreshStatuses(force: true) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    /// The setup state at a glance on the left, Quit on the right.
    private var footer: some View {
        HStack {
            Button { screen = .setup } label: {
                HStack(spacing: 7) {
                    Circle().fill(setupColor).frame(width: 8, height: 8)
                    Text(store.doctor?.summary ?? "Checking…")
                }
            }
            .buttonStyle(.pill)
            .help("Setup")

            Spacer()

            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.pill(.destructive))
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var setupColor: Color {
        guard let report = store.doctor else { return .gray }
        if report.hasErrors { return .red }
        if report.hasWarnings { return .orange }
        return .green
    }

    private func perform(_ action: ProfileRowView.Action, on profile: Profile) {
        actionError = nil
        store.lastError = nil
        do {
            switch action {
            case .newTerminal:
                try TerminalLauncher.run(TerminalLauncher.pinnedShellCommand(for: profile))
            case .login:
                try TerminalLauncher.run(TerminalLauncher.loginCommand(for: profile, claude: store.realBinary))
            case .logout:
                Task { await store.logout(profile) }
            case .showFolder:
                NSWorkspace.shared.activateFileViewerSelecting([profile.configDir])
            case .remove:
                screen = .remove(profile)
            }
        } catch {
            actionError = error.localizedDescription
        }
    }
}
