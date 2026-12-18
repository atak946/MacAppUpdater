import Darwin
import Foundation

/// Device and inode of a file: two paths with the same identity are hard links to one file.
struct FileIdentity: Sendable, Hashable {
    let device: Int64
    let inode: UInt64
}

/// A regular file under home that may have identical copies elsewhere.
struct DuplicateCandidate: Sendable {
    let url: URL
    /// Logical length in bytes; copies must match it exactly.
    let size: Int64
    /// Bytes allocated on disk; the reclaimable size when the volume cannot report private size.
    let allocatedSize: Int64
    let identity: FileIdentity
    /// Number of hard links; above 1, trashing this path frees nothing.
    let linkCount: UInt16
    let created: Date?
    let modified: Date?
    let accessed: Date?
}

extension DuplicateCandidate {
    /// `SF_DATALESS`: the file's content lives in the cloud; reading it would trigger a download.
    private static let datalessFlag: UInt32 = 0x4000_0000

    /// Builds a candidate from resource values plus `lstat`. Nil for symlinks, dataless files or failures.
    static func make(url: URL, values: URLResourceValues) -> DuplicateCandidate? {
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_flags & datalessFlag == 0 else { return nil }
        let size = Int64(info.st_size)
        let allocated = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? Int(info.st_blocks) * 512)
        return DuplicateCandidate(
            url: url,
            size: size,
            allocatedSize: allocated,
            identity: FileIdentity(device: Int64(info.st_dev), inode: UInt64(info.st_ino)),
            linkCount: UInt16(info.st_nlink),
            created: values.creationDate,
            modified: values.contentModificationDate,
            accessed: values.contentAccessDate
        )
    }
}
