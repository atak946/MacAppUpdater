import Darwin
import Foundation
import IOKit
import os

/// What the System page's summary line names: the Mac, its chip and how its cores split.
/// Read once from sysctl and the device tree; screenshots substitute `override`.
struct SystemHardwareInfo: Equatable, Sendable {
    /// "MacBook Pro"; nil when the device tree doesn't say.
    let modelName: String?
    /// "Apple M2 Pro".
    let chipName: String?
    /// Performance / efficiency logical cores; nil on Macs without core clusters (Intel).
    let performanceCores: Int?
    let efficiencyCores: Int?

    /// Set by the screenshot stage so the summary doesn't name the host.
    @MainActor static var override: SystemHardwareInfo?

    @MainActor static var current: SystemHardwareInfo { override ?? live }

    private static let live = SystemHardwareInfo(
        modelName: productName(),
        chipName: sysctlString("machdep.cpu.brand_string"),
        performanceCores: coreCount(level: 0),
        efficiencyCores: coreCount(level: 1)
    )

    private static let logger = Logger(subsystem: "com.macappupdater", category: "SystemHardwareInfo")

    // MARK: Readers

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let value = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    /// Only meaningful when the Mac has two core clusters.
    private static func coreCount(level: Int) -> Int? {
        guard let levels = sysctlInt("hw.nperflevels"), levels > 1 else { return nil }
        return sysctlInt("hw.perflevel\(level).logicalcpu")
    }

    /// Apple silicon: `IODeviceTree:/product` "product-name", e.g. "MacBook Pro (14-inch, 2023)" → "MacBook Pro".
    private static func productName() -> String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(entry) }
        guard let property = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0),
              let data = property.takeRetainedValue() as? Data
        else {
            logger.debug("No product-name in the device tree")
            return nil
        }
        let raw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\0").union(.whitespaces))
        let name = raw.components(separatedBy: " (").first ?? raw
        return name.isEmpty ? nil : name
    }
}
