import Darwin
import Foundation

/// Finds and stops processes whose executable lives inside an app bundle (helpers, agents).
struct BundleProcesses: Sendable {
    private static let gracePeriod: Duration = .seconds(2)
    private static let pollInterval: Duration = .milliseconds(100)
    private static let maxPathSize = 4 * Int(MAXPATHLEN)
    /// Room for processes started between sizing the buffer and filling it.
    private static let spareSlots = 64

    let bundle: URL

    func running() -> [pid_t] {
        guard let prefix = Self.kernelPath(of: bundle).map({ $0 + "/" }) else { return [] }
        return Self.allPIDs().filter { $0 > 0 && $0 != getpid() && Self.path(of: $0)?.hasPrefix(prefix) == true }
    }

    /// Asks the processes to exit, then kills the rest. Returns those this user may not stop.
    func stop() async -> [pid_t] {
        for signal in [SIGTERM, SIGKILL] {
            let pids = running()
            if pids.isEmpty { return [] }
            pids.forEach { _ = Darwin.kill($0, signal) }
            await waitForExit()
        }
        return running()
    }

    private func waitForExit() async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: Self.gracePeriod)
        while clock.now < deadline, !running().isEmpty {
            try? await Task.sleep(for: Self.pollInterval)
        }
    }

    /// The path as the kernel reports it; Foundation would strip a leading `/private`.
    private static func kernelPath(of url: URL) -> String? {
        guard let resolved = realpath(url.path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func allPIDs() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + spareSlots)
        let count = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        return Array(pids.prefix(max(0, Int(count))))
    }

    private static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: maxPathSize)
        let length = proc_pidpath(pid, &buffer, UInt32(maxPathSize))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}
