import Foundation

/// One line of the setup check, for example "Shim installed".
struct DoctorCheck: Identifiable, Hashable {
    enum State: Hashable { case ok, warning, error }

    let id: String
    /// Short text shown in the list.
    var title: String
    /// The specifics: paths, versions, what to do about it.
    var detail: String
    var state: State
}

/// The result of checking whether the shim is installed and in use.
struct DoctorReport: Hashable {
    var checks: [DoctorCheck]
    /// The real Claude Code binary, when the check found it.
    var realBinary: URL?
    var checkedAt: Date

    var hasErrors: Bool { checks.contains { $0.state == .error } }
    var hasWarnings: Bool { checks.contains { $0.state == .warning } }

    /// One or two words for the app's footer.
    var summary: String {
        if hasErrors { return "Setup needed" }
        if hasWarnings { return "Check setup" }
        return "Ready"
    }
}
