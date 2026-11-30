import AppKit
import SwiftUI

/// Whether the shim is installed and working, the buttons to install, repair
/// or uninstall it, and two preferences.
///
/// The top line says what to do in plain words. The technical specifics stay
/// folded away under Details.
struct SetupView: View {
    @Environment(ProfileStore.self) private var store
    @Binding var screen: Screen
    @AppStorage("showProfileNameInMenuBar") private var showName = true
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var showDetails = false
    @State private var justInstalled = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                BackButton { screen = .list }
                Text("Setup").font(.headline)
                Spacer()
                if store.isRunningDoctor {
                    ProgressView().controlSize(.small).frame(width: 38, height: 24)
                } else {
                    IconButton(systemImage: "arrow.clockwise", help: "Check again") {
                        Task { await store.runDoctor() }
                    }
                }
            }

            headline

            if let report = store.doctor {
                checkList(report)
                detailsToggle
                if showDetails { details(report) }
            }

            Divider()
            preferences

            if let message = error ?? store.lastError {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
    }

    // MARK: - Headline

    /// One sentence and the one button that matters right now.
    @ViewBuilder
    private var headline: some View {
        if let report = store.doctor {
            HStack(alignment: .center) {
                if needsInstall(report) {
                    Text("Install the shim to switch accounts from here.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Install", action: install)
                        .buttonStyle(.pill(.prominent))
                        .keyboardShortcut(.defaultAction)
                } else if report.hasErrors {
                    Text("Something needs attention below.").font(.callout)
                    Spacer()
                    Button("Repair", action: install).buttonStyle(.pill)
                } else {
                    if justInstalled {
                        Label("Installed. Open a new terminal window to start using it.",
                              systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if report.hasWarnings {
                        Text("Ready, with a warning below.").font(.callout)
                    } else {
                        Text("Ready. New terminals follow the active profile.")
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if report.hasWarnings {
                        Button("Repair", action: install).buttonStyle(.pill)
                    }
                    Button("Uninstall…") { screen = .uninstall }
                        .buttonStyle(.pill(.destructive))
                }
            }
        } else {
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking…").font(.callout)
            }
        }
    }

    /// True while the shim itself or its PATH entry is missing or stale,
    /// which is what the Install button fixes.
    private func needsInstall(_ report: DoctorReport) -> Bool {
        report.checks.contains { ($0.id == "shim" || $0.id == "zshrc") && $0.state == .error }
    }

    /// Whether there is anything on disk for Uninstall to remove.
    private var somethingInstalled: Bool {
        FileManager.default.fileExists(atPath: Paths.bin.path) || ShimInstaller.zshrcBlockState() != .missing
    }

    // MARK: - Checks

    private func checkList(_ report: DoctorReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(report.checks) { check in
                HStack(spacing: 8) {
                    Image(systemName: symbol(for: check.state))
                        .foregroundStyle(color(for: check.state))
                        .frame(width: 14)
                    Text(check.title).font(.callout)
                }
            }
        }
    }

    /// A full-width row, so the whole line opens the details and not just a
    /// small arrow.
    private var detailsToggle: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { showDetails.toggle() }
        } label: {
            HStack {
                Text("Details")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(showDetails ? 90 : 0))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.pill(.normal, shape: .rounded))
    }

    private func details(_ report: DoctorReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(report.checks) { check in
                Text(check.detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Repair", action: install).buttonStyle(.pill)
                Button("Open Folder") { NSWorkspace.shared.activateFileViewerSelecting([Paths.root]) }
                    .buttonStyle(.pill)
                Spacer()
                // Also offered here, because the headline hides it while
                // something is wrong, and that is when one may want it.
                if somethingInstalled, report.hasErrors {
                    Button("Uninstall…") { screen = .uninstall }
                        .buttonStyle(.pill(.destructive))
                }
            }
            Text("Version \(appVersion) · \(Paths.rootPath)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Preferences

    @ViewBuilder
    private var preferences: some View {
        Toggle("Show profile name in menu bar", isOn: $showName)
            .font(.callout)
        Toggle("Launch at login", isOn: $launchAtLogin)
            .font(.callout)
            .onChange(of: launchAtLogin) { _, enabled in
                do {
                    try LaunchAtLogin.set(enabled)
                    error = nil
                } catch {
                    self.error = error.localizedDescription
                    // Put the switch back to what the system actually has.
                    launchAtLogin = LaunchAtLogin.isEnabled
                }
            }
    }

    // MARK: - Helpers

    /// Install and Repair are the same action: write the scripts and the PATH
    /// entry again, then check the result.
    private func install() {
        Task {
            await store.installShim()
            justInstalled = store.doctor?.hasErrors == false
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    private func symbol(for state: DoctorCheck.State) -> String {
        switch state {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        }
    }

    private func color(for state: DoctorCheck.State) -> Color {
        switch state {
        case .ok: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}
