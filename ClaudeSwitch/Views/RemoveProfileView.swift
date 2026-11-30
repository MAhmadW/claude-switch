import SwiftUI

/// Asks before removing a profile, and says exactly what will happen.
struct RemoveProfileView: View {
    @Environment(ProfileStore.self) private var store
    let profile: Profile
    @Binding var screen: Screen
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                BackButton { screen = .list }
                Text("Remove “\(profile.title)”").font(.headline)
            }

            Text("Logs this profile out and moves its folder to the Trash.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(profile.configDir.path)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(profile.configDir.path)

            HStack {
                if working {
                    ProgressView().controlSize(.small)
                    Text("Removing…").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { screen = .list }
                    .buttonStyle(.pill)
                    .disabled(working)
                Button("Remove", action: remove)
                    .buttonStyle(.pill(.destructive))
                    .disabled(working)
            }
        }
        .padding(14)
    }

    private func remove() {
        working = true
        Task {
            // Any failure lands in `store.lastError`, which the list shows.
            await store.removeProfile(profile)
            working = false
            screen = .list
        }
    }
}
