import Foundation

/// Builders for detail formats: documented values that the dashboard and the
/// Agent pack recognize and show in a form suited to them.
///
/// Each helper returns a plain string for the `detail:` of `feature`, `view`
/// and `info`, or the `code:` of `error`. Nothing on the wire changes, and a
/// value written by hand in the same form is shown the same way.
///
/// ```swift
/// Trackless.feature("brew_started", detail: TracklessDetail.hourOfDay())
/// Trackless.error("feed_load_failed", code: TracklessDetail.httpStatus(404))
/// Trackless.feature("export", detail: TracklessDetail.outcome(.failed))
/// Trackless.feature("opened_from", detail: TracklessDetail.source(.widget))
/// ```
///
/// A helper given input it cannot write returns `nil` and, in a debug build,
/// logs one warning per process (silenced by `suppressWarnings`); the event is
/// then sent with no detail. Nothing throws.
///
/// Every helper is a pure function of its arguments and, for `hourOfDay` and
/// `partOfDay`, the device clock and time zone: nothing is stored and nothing
/// else is read. Values are built from integer calendar components of a
/// Gregorian calendar, so no locale, numbering system or non-Gregorian calendar
/// reaches one. The grammar and every limit mirror the reference builders in
/// the Trackless monorepo (`packages/shared-config/src/detailFormats.ts`).
public enum TracklessDetail {

    /// How an operation ended, for `outcome(_:)`.
    public enum Outcome: String, Sendable, CaseIterable {
        /// The operation finished as intended: `outcome.succeeded`.
        case succeeded
        /// The operation went wrong: `outcome.failed`.
        case failed
        /// The user or the app stopped the operation: `outcome.cancelled`.
        case cancelled
    }

    /// A permission's state, for `permission(_:)`.
    ///
    /// The SDK reads no permission itself and links no permission framework:
    /// the app maps its own status (`UNAuthorizationStatus`,
    /// `CLAuthorizationStatus`, `PHAuthorizationStatus`, …) to one of these
    /// cases, by the table in the guide's "Detail formats" section.
    public enum Permission: String, Sendable, CaseIterable {
        /// Full access: `perm.granted`.
        case granted
        /// Partial access, such as approximate location, selected photos or
        /// ephemeral notifications: `perm.limited`.
        case limited
        /// Quiet notifications, delivered without asking: `perm.provisional`.
        case provisional
        /// Refused, or turned off in Settings: `perm.denied`.
        case denied
        /// The app has not asked yet: `perm.undetermined`.
        case undetermined
    }

    /// How the app was opened from outside, for `source(_:)`.
    public enum Source: String, Sendable, CaseIterable {
        /// One of the app's widgets: `source.widget`.
        case widget
        /// A notification: `source.notification`.
        case notification
        /// A link the app handles (universal link or custom scheme):
        /// `source.deep_link`. Never send the link itself.
        case deepLink = "deep_link"
        /// A Home Screen quick action or the Shortcuts app: `source.shortcut`.
        case shortcut
        /// A Spotlight result: `source.spotlight`.
        case spotlight
        /// The app's App Clip: `source.app_clip`.
        case appClip = "app_clip"
        /// Any other route (Siri, Handoff, a Live Activity): `source.other`.
        case other
    }

    /// The most edges a `range` can have, so a range name has at most 17 values.
    static let rangeMaxEdges = 16

    /// Every `range` edge is below this: nine digits at most, short of the
    /// phone pattern's ten.
    static let rangeEdgeLimit = 1_000_000_000

    /// The largest one-number bucket (`range.<n>`). Nine digits standing alone
    /// are removed as an SSN, so edges that would write one are invalid.
    static let rangeSingleMax = 99_999_999

    /// The largest magnitude of a `urlerror` code, for the same reason.
    static let urlErrorCodeMax = 99_999_999

    // MARK: - Time of day

    /// The hour of `date` in the device's current time zone: `hour.00` …
    /// `hour.23`. The time zone itself is never sent.
    ///
    /// On a rarely used feature, an hour splits each day's count into cells
    /// that can each hold a single use; prefer `partOfDay(_:)` there.
    public static func hourOfDay(_ date: Date = .now) -> String {
        hourOfDay(date, deviceCalendar: .current)
    }

    /// The part of day of `date` in the device's current time zone:
    /// `part.night` (00–05), `part.morning` (06–11), `part.afternoon` (12–17)
    /// or `part.evening` (18–23).
    public static func partOfDay(_ date: Date = .now) -> String {
        partOfDay(date, deviceCalendar: .current)
    }

    /// `hourOfDay` against a given device calendar, of which only the time zone
    /// is used. Tests pass Buddhist and Islamic calendars here.
    static func hourOfDay(_ date: Date, deviceCalendar: Calendar) -> String {
        let hour = localHour(date, in: deviceCalendar.timeZone)
        return hour < 10 ? "hour.0\(hour)" : "hour.\(hour)"
    }

    /// `partOfDay` against a given device calendar, of which only the time zone
    /// is used.
    static func partOfDay(_ date: Date, deviceCalendar: Calendar) -> String {
        let parts = ["night", "morning", "afternoon", "evening"]
        return "part.\(parts[localHour(date, in: deviceCalendar.timeZone) / 6])"
    }

    /// The hour, 0–23, of `date` in `timeZone`, read from a Gregorian calendar
    /// with the POSIX locale, whatever calendar and locale the device uses.
    static func localHour(_ date: Date, in timeZone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = timeZone
        return min(max(calendar.component(.hour, from: date), 0), 23)
    }

    // MARK: - Range

    /// The bucket `value` falls in, given `edges`, the ascending lower bounds
    /// of the buckets. With `from: [0, 1, 2, 6, 11]`: below 0 → `range.under0`,
    /// 0 → `range.0`, 2…5 → `range.2to5`, 11 and up → `range.11plus`.
    ///
    /// Returns `nil` for invalid edges: none, more than 16, out of order or
    /// repeated, negative, a billion or more, or an edge above 99,999,999
    /// followed directly by the next integer (that bucket would be nine digits
    /// alone, which is removed as an SSN).
    public static func range(_ value: Int, from edges: [Int]) -> String? {
        range(value, from: edges, warnings: .shared)
    }

    static func range(_ value: Int, from edges: [Int], warnings: DetailWarnings) -> String? {
        guard isValidRangeEdges(edges), let first = edges.first, let last = edges.last else {
            return warnings.refuse(
                "range",
                "edges must be 1 to 16 strictly ascending integers from 0 to 999,999,999, "
                    + "with no edge above 99,999,999 followed directly by the next integer"
            )
        }
        if value < first { return "range.under\(first)" }
        if value >= last { return "range.\(last)plus" }
        var i = edges.count - 1
        while edges[i] > value { i -= 1 }
        let lo = edges[i]
        let hi = edges[i + 1] - 1
        return hi == lo ? "range.\(lo)" : "range.\(lo)to\(hi)"
    }

    /// True when `edges` can write `range` values.
    static func isValidRangeEdges(_ edges: [Int]) -> Bool {
        guard !edges.isEmpty, edges.count <= rangeMaxEdges else { return false }
        for (i, edge) in edges.enumerated() {
            guard edge >= 0, edge < rangeEdgeLimit else { return false }
            if i > 0 {
                let previous = edges[i - 1]
                guard edge > previous else { return false }
                if edge == previous + 1 && previous > rangeSingleMax { return false }
            }
        }
        return true
    }

    // MARK: - Outcome and flag

    /// How an operation ended: `outcome.succeeded`, `outcome.failed` or
    /// `outcome.cancelled`.
    public static func outcome(_ outcome: Outcome) -> String {
        "outcome.\(outcome.rawValue)"
    }

    /// A setting's state: `flag.on` or `flag.off`.
    public static func flag(_ isOn: Bool) -> String {
        isOn ? "flag.on" : "flag.off"
    }

    // MARK: - Permission and source

    /// A permission's state, for a session property sent from `onSessionStart`
    /// (`notifications_permission`, `location_permission`, …):
    /// `perm.granted`, `perm.limited`, `perm.provisional`, `perm.denied` or
    /// `perm.undetermined`.
    public static func permission(_ state: Permission) -> String {
        "perm.\(state.rawValue)"
    }

    /// How the app was opened from outside, for the detail of
    /// `feature("opened_from", …)` sent from each handler: `source.widget`,
    /// `source.notification`, `source.deep_link`, `source.shortcut`,
    /// `source.spotlight`, `source.app_clip` or `source.other`.
    public static func source(_ source: Source) -> String {
        "source.\(source.rawValue)"
    }

    // MARK: - Error codes

    /// An HTTP status code, for an `error` code or a detail: `404` →
    /// `http.404`. Returns `nil` outside 100–599.
    public static func httpStatus(_ code: Int) -> String? {
        httpStatus(code, warnings: .shared)
    }

    static func httpStatus(_ code: Int, warnings: DetailWarnings) -> String? {
        guard (100...599).contains(code) else {
            return warnings.refuse("httpStatus", "the code must be from 100 to 599")
        }
        return "http.\(code)"
    }

    /// A `URLError`'s code with its sign, for an `error` code:
    /// `.notConnectedToInternet` → `urlerror.-1009`. The dashboard names the
    /// documented `NSURLErrorDomain` codes. Returns `nil` for a code of more
    /// than eight digits, which no documented code has.
    public static func urlError(_ error: URLError) -> String? {
        urlError(code: error.code.rawValue, warnings: .shared)
    }

    static func urlError(code: Int, warnings: DetailWarnings) -> String? {
        guard code.magnitude <= UInt(urlErrorCodeMax) else {
            return warnings.refuse("urlError", "the code has more than eight digits")
        }
        return "urlerror.\(code)"
    }
}

/// The `TracklessDetail` helpers' one-time warnings: one per helper per
/// process, in debug builds only, through the SDK's usual warning channel.
final class DetailWarnings: @unchecked Sendable {

    /// The process-wide instance the public helpers use.
    static let shared = DetailWarnings(sink: Trackless.detailWarning)

    private let lock = NSLock()
    private var warned: Set<String> = []
    private let sink: @Sendable (String) -> Void

    init(sink: @escaping @Sendable (String) -> Void) {
        self.sink = sink
    }

    /// Warn once for `helper`, then answer `nil`. `reason` never quotes the
    /// caller's value.
    func refuse(_ helper: String, _ reason: String) -> String? {
        #if DEBUG
        if claim(helper) {
            sink(
                "TracklessDetail.\(helper) — \(reason); returned nil, so the event is sent "
                    + "with no detail (logged once)"
            )
        }
        #endif
        return nil
    }

    private func claim(_ helper: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return warned.insert(helper).inserted
    }
}
