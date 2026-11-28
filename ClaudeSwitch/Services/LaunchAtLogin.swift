import Foundation
import ServiceManagement

/// Starts Claude Switch when the user logs in to the Mac, using the system's
/// own login-item service. macOS lists the app under System Settings ›
/// General › Login Items, where the user can turn it off as well.
enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
