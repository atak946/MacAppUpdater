import Darwin
import Foundation

/// Short names (`p_comm`) of the processes currently running, read through libproc.
enum RunningProcessNames {
    // MARK: Constants

    /// Extra slots in case processes start between the count and the listing.
    private static let pidSlack = 64
    /// `proc_name` buffer size: twice `MAXCOMLEN` plus the terminator, as libproc expects.
    private static let nameBufferSize = Int(MAXCOMLEN) * 2 + 1

    /// Names of all running processes visible to this user. Empty when libproc fails.
    static func current() -> Set<String> {
        Set(allPIDs().compactMap(name(of:)))
    }

    private static func allPIDs() -> [pid_t] {
        let estimated = Int(proc_listallpids(nil, 0))
        guard estimated > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: estimated + pidSlack)
        let byteCount = Int32(pids.count * MemoryLayout<pid_t>.stride)
        let count = Int(proc_listallpids(&pids, byteCount))
        guard count > 0 else { return [] }
        return Array(pids.prefix(min(count, pids.count))).filter { $0 > 0 }
    }

    private static func name(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: nameBufferSize)
        let length = Int(proc_name(pid, &buffer, UInt32(buffer.count)))
        guard length > 0 else { return nil }
        let bytes = buffer.prefix(min(length, buffer.count)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
