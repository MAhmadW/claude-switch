import AppKit
import SwiftUI

/// Asks before uninstalling, offers to remove the profiles as well, and says
/// what is left to do afterwards.
struct UninstallView: View {
    @Environment(ProfileStore.self) private var store
    @Binding var screen: Screen
    @State private var removeProfiles = false
    @State private var working = false
    @State private var done = false

    private var namedProfiles: [Profile] {
        store.profiles.filter { !$0.isDefault }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                BackButton { screen = done ? .list : .setup }
                Text("Uninstall").font(.headline)
            }
            if done {
                finished
            } else {
                confirmation
            }
        }
        .padding(14)
    }

    @ViewBuilder
    private var confirmation: some View {
        Text("Removes the shim and its PATH entry. New terminals go back to your default login.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

        // Profiles stay unless this is ticked, so reinstalling later brings
        // every login back.
        if !namedProfiles.isEmpty {
            Toggle(isOn: $removeProfiles) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Also remove \(namedProfiles.count) profile\(namedProfiles.count == 1 ? "" : "s")")
                    Text("\(namedProfiles.map(\.title).joined(separator: ", ")). Each is logged out and its folder goes to the Trash.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.callout)
            .disabled(working)
        }

        if let error = store.lastError {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack {
            if working {
                ProgressView().controlSize(.small)
                Text(removeProfiles ? "Logging out and removing…" : "Removing…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Cancel") { screen = .setup }
                .buttonStyle(.pill)
                .disabled(working)
            Button("Uninstall", action: uninstall)
                .buttonStyle(.pill(.destructive))
                .disabled(working)
        }
    }

    @ViewBuilder
    private var finished: some View {
        Label("Uninstalled. Open a new terminal window to finish.", systemImage: "checkmark.circle.fill")
            .font(.callout)
            .foregroundStyle(.green)
            .fixedSize(horizontal: false, vertical: true)
        Text("To remove the app itself, quit it and move it to the Trash.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        HStack {
            Spacer()
            Button("Done") { screen = .list }
                .buttonStyle(.pill)
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.pill(.destructive))
        }
    }

    private func uninstall() {
        working = true
        store.lastError = nil
        Task {
            done = await store.uninstall(removeProfiles: removeProfiles)
            working = false
        }
    }
}
