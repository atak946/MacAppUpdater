import CryptoKit
import Darwin
import Foundation

/// Streams file contents through SHA-256. Never loads a whole file into memory.
struct FileContentHasher: Sendable {
    // MARK: Constants

    /// Bytes hashed for the quick first-pass comparison.
    static let prefixLength = 64 * 1_024
    /// Bytes read per chunk while hashing a whole file.
    private static let chunkSize = 1_024 * 1_024
    /// Chunks between cancellation checks.
    private static let cancellationInterval = 16

    // MARK: Hashing

    /// SHA-256 of the first `prefixLength` bytes. Nil when the file cannot be read.
    func prefixDigest(of url: URL) -> Data? {
        guard let handle = Self.open(url) else { return nil }
        defer { try? handle.close() }
        do {
            let data = try handle.read(upToCount: Self.prefixLength) ?? Data()
            return Data(SHA256.hash(data: data))
        } catch {
            return nil
        }
    }

    /// SHA-256 of the whole file, read in chunks. Nil when the file cannot be read
    /// or does not have `expectedSize` bytes (it changed during the scan).
    func fullDigest(of url: URL, expectedSize: Int64) throws -> Data? {
        guard let handle = Self.open(url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var total: Int64 = 0
        var chunks = 0
        while true {
            chunks += 1
            if chunks % Self.cancellationInterval == 0 { try Task.checkCancellation() }
            let chunk: Data
            do {
                // `read(upToCount:)` returns nil or empty data at end of file.
                chunk = try autoreleasepool { try handle.read(upToCount: Self.chunkSize) } ?? Data()
            } catch {
                return nil
            }
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
            total += Int64(chunk.count)
        }
        guard total == expectedSize else { return nil }
        return Data(hasher.finalize())
    }

    /// Opens `url` for reading without polluting the page cache.
    private static func open(_ url: URL) -> FileHandle? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        _ = fcntl(handle.fileDescriptor, F_NOCACHE, 1)
        return handle
    }
}
