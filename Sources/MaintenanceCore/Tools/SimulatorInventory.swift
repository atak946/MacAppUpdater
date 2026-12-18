import Foundation

/// One simulator device from `xcrun simctl list --json devices`.
public struct SimulatorDevice: Sendable, Equatable {
    public let udid: String
    public let name: String
    /// e.g. `com.apple.CoreSimulator.SimRuntime.iOS-17-2` (the key the device is listed under).
    public let runtimeIdentifier: String
    public let isAvailable: Bool
    public let dataPathSize: Int64?
}

/// One runtime disk image from `xcrun simctl runtime list -j`.
public struct SimulatorRuntimeImage: Sendable, Equatable {
    /// Image UUID, the argument `simctl runtime delete` takes.
    public let identifier: String
    public let runtimeIdentifier: String
    public let platformIdentifier: String
    public let version: String
    public let path: String
    public let sizeBytes: Int64?
    public let isDeletable: Bool
}

/// Pure parsing and selection for simulator cleanup; no process or file access.
public enum SimulatorInventoryParser {
    private struct DeviceList: Decodable {
        struct Device: Decodable {
            let udid: String
            let name: String
            let isAvailable: Bool?
            let dataPathSize: Int64?
        }
        let devices: [String: [Device]]
    }

    private struct RuntimeEntry: Decodable {
        let identifier: String
        let runtimeIdentifier: String?
        let platformIdentifier: String?
        let version: String?
        let path: String?
        let sizeBytes: Int64?
        let deletable: Bool?
    }

    /// Devices of `simctl list --json devices`; empty for unreadable output.
    public static func devices(fromJSON output: String) -> [SimulatorDevice] {
        guard let data = jsonObject(in: output),
              let list = try? JSONDecoder().decode(DeviceList.self, from: data) else { return [] }
        return list.devices.flatMap { runtime, devices in
            devices.map {
                SimulatorDevice(
                    udid: $0.udid, name: $0.name, runtimeIdentifier: runtime,
                    isAvailable: $0.isAvailable ?? true, dataPathSize: $0.dataPathSize
                )
            }
        }
    }

    /// Runtime images of `simctl runtime list -j`; entries without a runtime or path are dropped.
    public static func runtimes(fromJSON output: String) -> [SimulatorRuntimeImage] {
        guard let data = jsonObject(in: output),
              let entries = try? JSONDecoder().decode([String: RuntimeEntry].self, from: data) else { return [] }
        return entries.values.compactMap { entry in
            guard let runtime = entry.runtimeIdentifier, let path = entry.path, !path.isEmpty else { return nil }
            return SimulatorRuntimeImage(
                identifier: entry.identifier, runtimeIdentifier: runtime,
                platformIdentifier: entry.platformIdentifier ?? runtimePlatform(runtime),
                version: entry.version ?? "", path: path, sizeBytes: entry.sizeBytes,
                isDeletable: entry.deletable ?? false
            )
        }
        .sorted { $0.identifier < $1.identifier }
    }

    /// Deletable runtimes that no available device uses and that are not the newest of their platform.
    public static func removableRuntimes(
        _ runtimes: [SimulatorRuntimeImage], devices: [SimulatorDevice]
    ) -> [SimulatorRuntimeImage] {
        let used = Set(devices.filter(\.isAvailable).map(\.runtimeIdentifier))
        let newest = Dictionary(grouping: runtimes, by: \.platformIdentifier).compactMapValues { images in
            images.max { isOlder($0.version, than: $1.version) }?.identifier
        }
        return runtimes.filter { image in
            image.isDeletable && isValidIdentifier(image.identifier)
                && !used.contains(image.runtimeIdentifier)
                && newest[image.platformIdentifier] != image.identifier
        }
    }

    /// "iOS 17.2" from `com.apple.CoreSimulator.SimRuntime.iOS-17-2` (`xrOS` shown as visionOS).
    public static func runtimeName(_ runtimeIdentifier: String) -> String {
        let tail = runtimeIdentifier.components(separatedBy: "SimRuntime.").last ?? runtimeIdentifier
        let parts = tail.split(separator: "-").map(String.init)
        guard let platform = parts.first else { return runtimeIdentifier }
        let name = platform == "xrOS" ? "visionOS" : platform
        let version = parts.dropFirst().joined(separator: ".")
        return version.isEmpty ? name : "\(name) \(version)"
    }

    /// "iPhone 15 — iOS 17.2 (unavailable)".
    public static func deviceDisplayName(_ device: SimulatorDevice) -> String {
        "\(device.name) — \(runtimeName(device.runtimeIdentifier)) (unavailable)"
    }

    /// Device UDIDs and runtime image identifiers are canonical UUIDs.
    public static func isValidIdentifier(_ value: String) -> Bool {
        UUID(uuidString: value)?.uuidString == value.uppercased() && value.count == 36
    }

    /// Numeric dotted-version comparison ("17.10" is newer than "17.9").
    static func isOlder(_ lhs: String, than rhs: String) -> Bool {
        let left = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(left.count, right.count) {
            let (l, r) = (index < left.count ? left[index] : 0, index < right.count ? right[index] : 0)
            if l != r { return l < r }
        }
        return false
    }

    private static func runtimePlatform(_ runtimeIdentifier: String) -> String {
        runtimeName(runtimeIdentifier).split(separator: " ").first.map(String.init) ?? runtimeIdentifier
    }

    /// The outermost `{…}` of the output; the runner merges stderr warnings into stdout.
    static func jsonObject(in output: String) -> Data? {
        guard let start = output.firstIndex(of: "{"), let end = output.lastIndex(of: "}"), start < end else { return nil }
        return Data(output[start...end].utf8)
    }
}
