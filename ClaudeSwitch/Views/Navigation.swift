import SwiftUI

/// The screens of the menu bar panel.
///
/// The panel shows one screen at a time and swaps it in place. Each screen
/// gets a binding to the current value and sets it to move elsewhere. Sheets
/// are avoided because they misbehave inside a menu bar panel.
enum Screen: Hashable {
    /// The profile list. Where the panel opens.
    case list
    /// The form for a new profile.
    case add
    /// Installation status, repair and preferences.
    case setup
    /// Confirmation before uninstalling.
    case uninstall
    /// Confirmation before removing one profile.
    case remove(Profile)
}

/// A pill holding just a symbol, used for back and refresh.
struct IconButton: View {
    let systemImage: String
    /// Shown as the tooltip, and read out by VoiceOver.
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.pill)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// The back arrow at the top left of every screen except the list.
struct BackButton: View {
    let action: () -> Void

    var body: some View {
        IconButton(systemImage: "chevron.left", help: "Back", action: action)
    }
}
