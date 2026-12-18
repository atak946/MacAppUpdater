import Darwin
import Foundation

/// Reads `ATTR_CMNEXT_PRIVATESIZE` via `getattrlist(2)`: the bytes a file does not share with
/// APFS clones. A fully cloned file (and its source) reports 0, so trashing it frees nothing.
/// Nil when the volume does not support the attribute (e.g. HFS+, exFAT, network volumes).
enum APFSPrivateSize {
    /// Room for: u_int32 length, attribute_set_t (5 × u_int32), off_t private size, plus slack.
    private static let bufferSize = 64
    private static let lengthFieldSize = MemoryLayout<UInt32>.size

    static func of(_ url: URL) -> Int64? {
        var request = attrlist()
        request.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        request.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        request.forkattr = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE)
        let options = UInt32(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED | FSOPT_PACK_INVAL_ATTRS)
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        let status = buffer.withUnsafeMutableBytes { raw in
            getattrlist(url.path, &request, raw.baseAddress, raw.count, options)
        }
        guard status == 0 else { return nil }
        return buffer.withUnsafeBytes { raw -> Int64? in
            let returned = raw.loadUnaligned(fromByteOffset: lengthFieldSize, as: attribute_set_t.self)
            guard returned.forkattr & attrgroup_t(ATTR_CMNEXT_PRIVATESIZE) != 0 else { return nil }
            let offset = lengthFieldSize + MemoryLayout<attribute_set_t>.size
            let size = raw.loadUnaligned(fromByteOffset: offset, as: Int64.self)
            return max(size, 0)
        }
    }
}
