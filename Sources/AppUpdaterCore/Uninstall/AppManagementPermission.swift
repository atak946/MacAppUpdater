import Foundation

/// Whether macOS lets this app modify other apps (Privacy & Security → App Management).
/// Without it even root cannot move another developer's app on behalf of this one.
public enum AppManagementPermission: Sendable, Hashable {
    case granted
    case denied
    /// Not asked yet, or macOS did not answer; the system asks on the first attempt.
    case undetermined

    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles"
    )

    /// Asks TCC without showing a prompt.
    public static var current: AppManagementPermission {
        resolve(
            appBundles: preflight("kTCCServiceSystemPolicyAppBundles"),
            allFiles: preflight("kTCCServiceSystemPolicyAllFiles")
        )
    }

    /// Full Disk Access includes App Management. `nil` means the query is unavailable.
    static func resolve(appBundles: Int32?, allFiles: Int32?) -> AppManagementPermission {
        if appBundles == Answer.granted || allFiles == Answer.granted { return .granted }
        return appBundles == Answer.denied ? .denied : .undetermined
    }

    private enum Answer {
        static let granted: Int32 = 0
        static let denied: Int32 = 1
    }

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32

    /// There is no public API for this. The symbol is looked up at run time, so if a macOS release
    /// drops it the answer is only `undetermined`.
    private static func preflight(_ service: String) -> Int32? {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY),
              let symbol = dlsym(handle, "TCCAccessPreflight")
        else { return nil }
        return unsafeBitCast(symbol, to: Preflight.self)(service as CFString, nil)
    }
}
