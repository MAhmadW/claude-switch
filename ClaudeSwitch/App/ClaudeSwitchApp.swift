import SwiftUI

/// The app lives in the menu bar only: no Dock icon and no main window.
@main
struct ClaudeSwitchApp: App {
    @State private var store: ProfileStore
    @AppStorage("showProfileNameInMenuBar") private var showName = true

    init() {
        // Flags such as --doctor do their job and exit here, before any UI
        // and before the store starts watching anything.
        HeadlessCommands.runIfRequested()
        _store = State(initialValue: ProfileStore())
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView()
                .environment(store)
        } label: {
            // An image and a text side by side show both in the menu bar.
            // A `Label` would show its icon only.
            HStack {
                Image(nsImage: MenuBarIcon.image)
                if showName {
                    Text(store.activeTitle)
                }
            }
            .accessibilityLabel("Claude Switch, \(store.activeTitle)")
        }
        .menuBarExtraStyle(.window)
    }
}
