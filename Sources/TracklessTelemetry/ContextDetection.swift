import Foundation
#if os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#endif

/// Detects coarse device context from system APIs.
///
/// Privacy invariants enforced:
/// - NO IDFA collection (no AdSupport framework)
/// - NO IDFV collection (no UIDevice.identifierForVendor)
/// - NO device name or model string (Invariant 2)
/// - NO carrier info or telephony data
/// - NO IP-based geolocation (Invariant 4)
/// - Region from system Locale only, never from network info
/// - NO record about this installation or its acquisition: no install date, no
///   App Store receipt, no file timestamps. Only runtime properties the OS
///   exposes to every app and constants compiled into the app itself.
enum ContextDetection {

    /// The version this build reports, without the platform prefix.
    private static let version = "0.8.0"

    /// The `platform` dimension for this build.
    ///
    /// `#if os(macOS)` is true only for a **native AppKit** build. Mac Catalyst
    /// and "Designed for iPad" apps compile as `os(iOS)` and so keep reporting
    /// `"ios"` — which is correct: they are UIKit apps with UIKit's lifecycle,
    /// and the SDK behaves as it does on an iPad there.
    #if os(macOS)
    static let platform = "macos"
    #else
    static let platform = "ios"
    #endif

    /// `<platform>/<version>`, e.g. `"macos/0.8.0"`. One Swift package publishes
    /// both, so the version after the slash is the same on either platform.
    static let sdkVersion = "\(platform)/\(version)"

    /// Detect coarse device context, reading the device class on the main
    /// actor if it is not cached yet.
    static func detect() async -> TracklessEventContext {
        detectReportingOmissions(deviceClass: await readDeviceClass()).context
    }

    /// Detect coarse device context, captured once at configure time, plus the
    /// names of the fields left out because ingest would reject them (see
    /// `omittingInvalid(_:)`).
    ///
    /// - Parameter deviceClass: the device class, read on the main actor
    ///   (`cachedDeviceClass` or `readDeviceClass()`), since UIKit's idiom
    ///   may not be read from the SDK's actor.
    static func detectReportingOmissions(
        deviceClass: String?
    ) -> (context: TracklessEventContext, omitted: [String]) {
        omittingInvalid(TracklessEventContext(
            platform: platform,
            osVersion: detectOsVersion(),
            deviceClass: deviceClass,
            region: detectRegion(),
            language: detectLanguage(),
            appVersion: detectAppVersion(),
            buildNumber: detectBuildNumber(),
            sdkVersion: sdkVersion
        ))
    }

    /// Leave out any of `appVersion`, `buildNumber` and `osVersion` that ingest
    /// would reject. Ingest validates the whole payload, so one bad value (an
    /// empty `CFBundleVersion`, a `CFBundleShortVersionString` of `"1.0 (42)"`)
    /// would cost the app every batch; without the field the batch is accepted
    /// and only that dimension is missing.
    ///
    /// Pure. `omitted` names the fields, never their values.
    static func omittingInvalid(
        _ context: TracklessEventContext
    ) -> (context: TracklessEventContext, omitted: [String]) {
        var omitted: [String] = []
        func keep(_ value: String?, _ field: String, _ isValid: (String) -> Bool) -> String? {
            guard let value else { return nil }
            if isValid(value) { return value }
            omitted.append(field)
            return nil
        }
        let appVersion = keep(context.appVersion, "appVersion", isValidAppVersion)
        let buildNumber = keep(context.buildNumber, "buildNumber", isValidAppVersion)
        let osVersion = keep(context.osVersion, "osVersion", isValidOsVersion)
        let cleaned = TracklessEventContext(
            platform: context.platform,
            osVersion: osVersion,
            deviceClass: context.deviceClass,
            region: context.region,
            language: context.language,
            appVersion: appVersion,
            buildNumber: buildNumber,
            sdkVersion: context.sdkVersion
        )
        return (cleaned, omitted)
    }

    /// The warning for a field `omittingInvalid(_:)` left out. Names the field only.
    static func omittedWarning(_ field: String) -> String {
        if field == "osVersion" {
            return "osVersion could not be read as a version number — left out of every payload"
        }
        let source = field == "appVersion" ? "CFBundleShortVersionString" : "CFBundleVersion"
        return "\(field) (\(source) in Info.plist) is not 1–50 letters, digits, \".\", \"_\" or \"-\" "
            + "— left out of every payload"
    }

    /// Ingest's rule for `appVersion` and `buildNumber`: 1–50 ASCII letters,
    /// digits, `.`, `_` or `-`.
    static func isValidAppVersion(_ value: String) -> Bool {
        let scalars = value.unicodeScalars
        guard (1...50).contains(scalars.count) else { return false }
        return scalars.allSatisfy { scalar in
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", ".", "_", "-": return true
            default: return false
            }
        }
    }

    /// Ingest's rule for `osVersion`: one to three dot-separated runs of ASCII digits.
    static func isValidOsVersion(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
        }
    }

    // MARK: - Private

    /// Extract major OS version only.
    private static func detectOsVersion() -> String? {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion)"
    }

    // MARK: - Device class

    /// The device class once read, for the life of the process: the idiom
    /// never changes while the app runs. Nil until the first read.
    private static let deviceClassCache = DeviceClassCache()

    /// The device class if it can be had without a suspension point: on macOS
    /// always, on UIKit platforms once it has been read on the main actor.
    /// The outer optional is nil when it has not been read yet.
    static var cachedDeviceClass: String?? {
        #if os(iOS) || os(tvOS) || os(visionOS)
        return deviceClassCache.value
        #elseif os(macOS)
        return .some("desktop")
        #else
        return .some(nil)
        #endif
    }

    /// Read the device class now when the caller is on the main thread, so
    /// the actor's `configure` finds it cached and never has to hop to the
    /// main actor. Called by `Trackless.configure`, which apps call from the
    /// main thread almost always; off it, this does nothing.
    static func primeDeviceClass() {
        #if os(iOS) || os(tvOS) || os(visionOS)
        guard Thread.isMainThread, deviceClassCache.value == nil else { return }
        let read = MainActor.assumeIsolated { deviceClassOnMain() }
        deviceClassCache.store(read)
        #endif
    }

    /// The device class, reading it on the main actor if nothing has yet.
    static func readDeviceClass() async -> String? {
        if let cached = cachedDeviceClass { return cached }
        #if os(iOS) || os(tvOS) || os(visionOS)
        let read = await MainActor.run { deviceClassOnMain() }
        deviceClassCache.store(read)
        return read
        #else
        return nil
        #endif
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    /// `UIDevice` is main-actor isolated, so the idiom is read there.
    @MainActor
    private static func deviceClassOnMain() -> String? {
        deviceClass(for: UIDevice.current.userInterfaceIdiom)
    }

    /// Map an idiom to the `deviceClass` dimension. Pure.
    static func deviceClass(for idiom: UIUserInterfaceIdiom) -> String? {
        switch idiom {
        case .phone:
            return "phone"
        case .pad:
            return "tablet"
        case .mac:
            return "desktop"
        case .tv:
            return "desktop"
        case .carPlay:
            return nil
        case .vision:
            return nil
        case .unspecified:
            return nil
        @unknown default:
            return nil
        }
    }
    #endif

    // MARK: - Locale and bundle

    /// Extract country code from system Locale (e.g., "US").
    /// Derived from system setting, NOT from IP address.
    private static func detectRegion() -> String? {
        if #available(iOS 16, macOS 13, *) {
            return Locale.current.region?.identifier
        } else {
            // iOS 15 / macOS 12 fallback
            return Locale.current.regionCode
        }
    }

    /// Extract ISO 639-1 language code from system Locale (e.g., "en", "fr").
    /// Derived from system setting only.
    private static func detectLanguage() -> String? {
        if #available(iOS 16, macOS 13, *) {
            return Locale.current.language.languageCode?.identifier.lowercased()
        } else {
            // iOS 15 / macOS 12 fallback — extract language from locale identifier
            let identifier = Locale.current.identifier
            let language = identifier.components(separatedBy: CharacterSet(charactersIn: "_-")).first
            return language?.lowercased()
        }
    }

    /// App version from Bundle.main (e.g., "1.2.3").
    private static func detectAppVersion() -> String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// Build number from Bundle.main (e.g., "42").
    private static func detectBuildNumber() -> String? {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String
    }
}

/// The device class read once per process. A class with a lock rather than an
/// actor, so a cached read needs no suspension point.
final class DeviceClassCache: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String??

    /// Nil until `store(_:)` has run; then the stored device class, which may
    /// itself be nil.
    var value: String?? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func store(_ deviceClass: String?) {
        lock.lock()
        defer { lock.unlock() }
        stored = .some(deviceClass)
    }
}
