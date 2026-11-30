import SwiftUI

/// What the menu bar panel contains: one screen at a time, swapped in place.
struct MenuContentView: View {
    @Environment(ProfileStore.self) private var store
    @State private var screen: Screen = .list

    var body: some View {
        Group {
            switch screen {
            case .list:
                ProfileListView(screen: $screen)
            case .add:
                AddProfileView(screen: $screen)
            case .setup:
                SetupView(screen: $screen)
            case .uninstall:
                UninstallView(screen: $screen)
            case .remove(let profile):
                RemoveProfileView(profile: profile, screen: $screen)
            }
        }
        .frame(width: 340)
        .task {
            // Runs whenever the panel opens. Reading the folders is instant;
            // the two checks below start processes, so each limits itself to
            // about once a minute.
            store.reload()
            if setupCheckIsStale { await store.runDoctor() }
            await store.refreshStatuses()
        }
    }

    private var setupCheckIsStale: Bool {
        guard let report = store.doctor else { return true }
        return Date().timeIntervalSince(report.checkedAt) > 60
    }
}
