import Foundation
import SystemConfiguration

/// Names the interface carrying the default route, from the dynamic store and the
/// SystemConfiguration interface list. Needs no permission; the Wi-Fi network name does
/// (Location Services), so it is not read.
enum NetworkInterfaceReader {
    private static let primaryKey = "State:/Network/Global/IPv4"

    /// Nil when there is no default route.
    static func primary() -> NetworkInterfaceInfo? {
        guard let store = SCDynamicStoreCreate(nil, "com.macappupdater.monitor" as CFString, nil, nil),
              let global = SCDynamicStoreCopyValue(store, primaryKey as CFString) as? [String: Any],
              let bsdName = global["PrimaryInterface"] as? String else { return nil }
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let match = interfaces.first { (SCNetworkInterfaceGetBSDName($0) as String?) == bsdName }
        let type = match.flatMap { SCNetworkInterfaceGetInterfaceType($0) as String? }
        let display = match.flatMap { SCNetworkInterfaceGetLocalizedDisplayName($0) as String? } ?? bsdName
        return NetworkInterfaceInfo(bsdName: bsdName, kind: kind(type: type, bsdName: bsdName), displayName: display)
    }

    /// `kSCNetworkInterfaceTypeIEEE80211` / `kSCNetworkInterfaceTypeEthernet`, spelled out to keep
    /// the C globals out of strict-concurrency checking.
    private static let wifiType = "IEEE80211"
    private static let ethernetType = "Ethernet"

    static func kind(type: String?, bsdName: String) -> NetworkInterfaceKind {
        if type == wifiType { return .wifi }
        if type == ethernetType { return .ethernet }
        let tunnels = ["utun", "ipsec", "ppp", "tun", "tap"]
        if type == nil, tunnels.contains(where: bsdName.hasPrefix) { return .vpn }
        return .other
    }
}
