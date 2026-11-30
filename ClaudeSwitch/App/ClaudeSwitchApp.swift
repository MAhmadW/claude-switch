import AppKit
import SwiftUI

/// The app lives in the menu bar only: no Dock icon and no main window.
/// For now the panel is a placeholder; later commits fill it in.
@main
struct ClaudeSwitchApp: App {
    init() {
        // Flags such as --doctor do their job and exit here, before any UI.
        HeadlessCommands.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra {
            VStack(spacing: 12) {
                Text("Claude Switch")
                    .font(.headline)
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .padding()
        } label: {
            Image(nsImage: MenuBarIcon.image)
                .accessibilityLabel("Claude Switch")
        }
        .menuBarExtraStyle(.window)
    }
}
