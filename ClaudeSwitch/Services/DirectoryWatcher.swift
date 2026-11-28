import Foundation

/// Tells the app when files or folders change on disk.
///
/// Profiles can change without the app doing anything: the CLI switches the
/// active profile, or Claude Code finishes a login and writes its config. The
/// watcher notices, waits a moment for the burst of changes to settle, and
/// calls back once on the main thread.
final class DirectoryWatcher {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var pending: DispatchWorkItem?
    private let onChange: @MainActor () -> Void

    init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
    }

    /// Replaces whatever was watched before with these locations. Ones that
    /// do not exist are skipped.
    func watch(_ urls: [URL]) {
        stop()
        for url in urls {
            // O_EVTONLY opens for change notifications only, so the watcher
            // never keeps a volume from being unmounted.
            let descriptor = open(url.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete, .attrib, .extend],
                queue: .main)
            source.setEventHandler { [weak self] in self?.schedule() }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
    }

    /// Restarts a quarter-second timer on every event, so one switch or one
    /// login produces a single callback.
    private func schedule() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            MainActor.assumeIsolated { self.onChange() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func stop() {
        pending?.cancel()
        sources.forEach { $0.cancel() }
        sources.removeAll()
    }

    deinit { stop() }
}
