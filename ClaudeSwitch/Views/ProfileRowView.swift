import SwiftUI

/// One profile in the list: a check mark when it is active, its name, its
/// account underneath, and a menu of things to do with it.
///
/// The row only displays and reports. Clicking it calls `onSelect`; picking a
/// menu item calls `onAction`. The list decides what those mean.
struct ProfileRowView: View {
    enum Action { case newTerminal, login, logout, showFolder, remove }

    let profile: Profile
    let isActive: Bool
    let loginState: ProfileStore.LoginState
    let subtitle: String
    let plan: String?
    let onSelect: () -> Void
    let onAction: (Action) -> Void

    @State private var hovering = false
    @State private var menuHovering = false

    private var isLoggedIn: Bool { loginState == .loggedIn }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 16))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(profile.title).fontWeight(isActive ? .semibold : .regular)
                    if let plan {
                        Text(plan)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(loginState == .loggedOut ? Color.orange : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(subtitle)
            }

            Spacer(minLength: 4)
            menu
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.07) : Color.clear)
        )
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(isActive ? "Active" : "Make active")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
    }

    /// The default profile is the stock Claude Code login, which this app
    /// never logs out or removes, so it gets a shorter menu.
    private var menu: some View {
        Menu {
            Button("New Terminal with This Profile") { onAction(.newTerminal) }
            if !profile.isDefault {
                Button(isLoggedIn ? "Log In Again…" : "Log In…") { onAction(.login) }
                if isLoggedIn {
                    Button("Log Out") { onAction(.logout) }
                }
            }
            Button("Show Folder") { onAction(.showFolder) }
            if !profile.isDefault {
                Divider()
                Button("Remove…", role: .destructive) { onAction(.remove) }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(menuHovering ? 0.14 : (hovering ? 0.06 : 0)))
        )
        .onHover { menuHovering = $0 }
        .help("Actions")
    }
}
