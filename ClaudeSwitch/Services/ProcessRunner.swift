import Foundation

/// What a finished child process left behind.
struct ProcessResult {
    var status: Int32
    var stdout: String
    var stderr: String
    /// True when the process was still running at the deadline and was stopped.
    var timedOut: Bool
}

/// Runs short command-line tools (`claude`, `security`, `zsh`) and collects
/// their output, without blocking the main thread.
enum ProcessRunner {
    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    /// A value shared between the threads below, guarded by a lock.
    private final class Locked<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value
        init(_ value: Value) { self.value = value }
        func set(_ newValue: Value) { lock.lock(); value = newValue; lock.unlock() }
        func get() -> Value { lock.lock(); defer { lock.unlock() }; return value }
    }

    /// Runs `executable` with `arguments` and returns once it has exited.
    ///
    /// - Parameters:
    ///   - environment: the child's environment; nil inherits this app's.
    ///   - timeout: seconds after which a process that is still running is terminated.
    static func run(_ executable: URL,
                    _ arguments: [String],
                    environment: [String: String]? = nil,
                    timeout: TimeInterval = 20) async throws -> ProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                if let environment { process.environment = environment }
                process.standardInput = FileHandle.nullDevice
                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: Failure(
                        message: "Could not start \(executable.lastPathComponent): \(error.localizedDescription)"))
                    return
                }

                // Both pipes are read at the same time. Reading one after the
                // other would stall if the child filled the one not being read.
                let stderrData = Locked(Data())
                let stderrDone = DispatchGroup()
                stderrDone.enter()
                DispatchQueue.global(qos: .utility).async {
                    stderrData.set(stderr.fileHandleForReading.readDataToEndOfFile())
                    stderrDone.leave()
                }

                let timedOut = Locked(false)
                let deadline = DispatchWorkItem {
                    if process.isRunning {
                        timedOut.set(true)
                        process.terminate()
                    }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)

                let stdoutData = stdout.fileHandleForReading.readDataToEndOfFile()
                stderrDone.wait()
                process.waitUntilExit()
                deadline.cancel()

                continuation.resume(returning: ProcessResult(
                    status: process.terminationStatus,
                    stdout: String(decoding: stdoutData, as: UTF8.self),
                    stderr: String(decoding: stderrData.get(), as: UTF8.self),
                    timedOut: timedOut.get()))
            }
        }
    }
}
