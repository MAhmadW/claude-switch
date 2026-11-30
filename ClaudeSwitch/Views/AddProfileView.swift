import SwiftUI

/// The form for a new profile: choose a name, then log in.
///
/// Creating a profile only makes an empty folder. The login itself happens in
/// a Terminal window, run by Claude Code.
struct AddProfileView: View {
    @Environment(ProfileStore.self) private var store
    @Binding var screen: Screen
    @State private var name = ""
    @State private var error: String?
    @FocusState private var nameFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var problem: ProfileName.Problem? {
        ProfileName.validate(trimmedName, existing: store.profileNames)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                BackButton { screen = .list }
                Text("New Profile").font(.headline)
            }

            Text("A separate Claude Code login with its own settings and history.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("Name, e.g. work", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
                .onSubmit(create)

            Text(hint)
                .font(.caption)
                .foregroundStyle(trimmedName.isEmpty || problem == nil ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)

            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel") { screen = .list }
                    .buttonStyle(.pill)
                Button("Create & Log In", action: create)
                    .buttonStyle(.pill(.prominent))
                    .disabled(problem != nil)
            }
        }
        .padding(14)
        .onAppear {
            // The panel is still animating in when this runs, and a field
            // focused that early does not take the keyboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { nameFocused = true }
        }
    }

    /// Guidance while the field is empty, the problem while the name is not
    /// usable, and what the button does once it is.
    private var hint: String {
        if trimmedName.isEmpty { return "Letters, digits, dot, underscore, hyphen." }
        return problem?.message ?? "Opens Terminal to sign in."
    }

    private func create() {
        guard problem == nil else { return }
        let profile: Profile
        do {
            profile = try store.createProfile(named: trimmedName)
        } catch {
            self.error = error.localizedDescription
            return
        }
        // The profile exists from here on. If Terminal cannot be opened, the
        // list shows why, and the profile's own menu offers "Log In…" again.
        do {
            try TerminalLauncher.run(TerminalLauncher.loginCommand(for: profile, claude: store.realBinary))
        } catch {
            store.lastError = "Created “\(profile.name)”, but could not open Terminal: \(error.localizedDescription)"
        }
        screen = .list
    }
}
