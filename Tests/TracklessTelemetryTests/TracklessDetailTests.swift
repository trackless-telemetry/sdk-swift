import Foundation
import Testing
@testable import TracklessTelemetry

/// `TracklessDetail` — the detail-format builders (docs/requirements/sdks.md §8.4).
///
/// The range, HTTP and hour tables are the rows the web SDK's
/// `__tests__/detail.test.ts` holds against the TypeScript reference builders
/// in shared-config; in the monorepo that test fails if these copies drift.
@Suite("TracklessDetail")
struct TracklessDetailTests {

    /// Value, edges, then the value written, or nil when the helper refuses.
    static let rangeTable: [(Int, [Int], String?)] = [
        (-1, [0, 1, 2, 6, 11], "range.under0"),
        (0, [0, 1, 2, 6, 11], "range.0"),
        (1, [0, 1, 2, 6, 11], "range.1"),
        (2, [0, 1, 2, 6, 11], "range.2to5"),
        (5, [0, 1, 2, 6, 11], "range.2to5"),
        (6, [0, 1, 2, 6, 11], "range.6to10"),
        (10, [0, 1, 2, 6, 11], "range.6to10"),
        (11, [0, 1, 2, 6, 11], "range.11plus"),
        (1000000000000, [0, 1, 2, 6, 11], "range.11plus"),
        (9, [10, 100, 1000], "range.under10"),
        (-5, [10, 100, 1000], "range.under10"),
        (10, [10, 100, 1000], "range.10to99"),
        (999, [10, 100, 1000], "range.100to999"),
        (1000, [10, 100, 1000], "range.1000plus"),
        (4, [5], "range.under5"),
        (5, [5], "range.5plus"),
        (5, [999999999], "range.under999999999"),
        (999999999, [999999999], "range.999999999plus"),
        (999999999, [0, 999999999], "range.999999999plus"),
        (5, [0, 999999999], "range.0to999999998"),
        (100000000, [100000000, 500000001], "range.100000000to500000000"),
        (500000001, [100000000, 500000001], "range.500000001plus"),
        (99999999, [99999999, 100000000], "range.99999999"),
        (100000000, [99999999, 100000000], "range.100000000plus"),
        (3, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], "range.3"),
        (15, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], "range.15plus"),
        // Invalid edges: none, 17, out of order, repeated, negative, a billion, and an
        // edge above 99,999,999 followed by the next integer (a nine-digit one-number bucket).
        (5, [], nil),
        (5, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], nil),
        (5, [0, 5, 3], nil),
        (5, [0, 5, 5], nil),
        (5, [-1, 5], nil),
        (5, [0, 1000000000], nil),
        (100000000, [100000000, 100000001], nil),
    ]

    /// HTTP status, then the value written, or nil outside 100–599.
    static let httpTable: [(http: Int, String?)] = [
        (http: 100, "http.100"),
        (http: 200, "http.200"),
        (http: 404, "http.404"),
        (http: 599, "http.599"),
        (http: 99, nil),
        (http: 600, nil),
        (http: 0, nil),
        (http: -404, nil),
    ]

    /// Local hour, then `hourOfDay` and `partOfDay` for it.
    static let hourTable: [(hour: Int, String, String)] = [
        (hour: 0, "hour.00", "part.night"),
        (hour: 5, "hour.05", "part.night"),
        (hour: 6, "hour.06", "part.morning"),
        (hour: 11, "hour.11", "part.morning"),
        (hour: 12, "hour.12", "part.afternoon"),
        (hour: 17, "hour.17", "part.afternoon"),
        (hour: 18, "hour.18", "part.evening"),
        (hour: 23, "hour.23", "part.evening"),
    ]

    /// `URLError` code, then the value written, or nil past eight digits.
    static let urlErrorTable: [(Int, String?)] = [
        (-1009, "urlerror.-1009"),
        (-1001, "urlerror.-1001"),
        (-1, "urlerror.-1"),
        (0, "urlerror.0"),
        (-99999999, "urlerror.-99999999"),
        (99999999, "urlerror.99999999"),
        (-100000000, nil),
        (100000000, nil),
        (Int.min, nil),
    ]

    /// A recorder-backed warning sink, so a test sees its own one-time warnings.
    private static func warnings() -> (DetailWarnings, WarningRecorder) {
        let recorder = WarningRecorder()
        return (DetailWarnings(sink: { recorder.record($0) }), recorder)
    }

    /// A calendar standing in for the device's, with `zone` as its time zone.
    private static func device(
        _ zone: String,
        calendar identifier: Calendar.Identifier = .gregorian,
        locale: String = "en_US"
    ) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: locale)
        return calendar
    }

    /// A date at the given wall-clock time in `zone`.
    private static func date(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0,
        in zone: String
    ) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        )!
    }

    private static func utc(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    /// Every value the helpers can write, plus the §8.4.2 boundary rows.
    static func everyOutput() -> [String] {
        var values: [String] = []
        let utc = device("UTC")
        for h in 0..<24 {
            let at = date(2026, 1, 15, h, 30, in: "UTC")
            values.append(TracklessDetail.hourOfDay(at, deviceCalendar: utc))
            values.append(TracklessDetail.partOfDay(at, deviceCalendar: utc))
        }
        for outcome in TracklessDetail.Outcome.allCases { values.append(TracklessDetail.outcome(outcome)) }
        values.append(TracklessDetail.flag(true))
        values.append(TracklessDetail.flag(false))
        for state in TracklessDetail.Permission.allCases { values.append(TracklessDetail.permission(state)) }
        for source in TracklessDetail.Source.allCases { values.append(TracklessDetail.source(source)) }
        for code in 100...599 { values.append(TracklessDetail.httpStatus(code)!) }
        for (value, edges, expected) in rangeTable where expected != nil {
            values.append(TracklessDetail.range(value, from: edges)!)
        }
        for (code, expected) in urlErrorTable where expected != nil {
            values.append(TracklessDetail.urlError(URLError(URLError.Code(rawValue: code)))!)
        }
        values += [
            "range.under999999999",
            "range.100000000to500000000",
            "range.999999999plus",
            "urlerror.-99999999",
        ]
        return values
    }

    // MARK: - range

    @Test("range writes each row of the shared table")
    func rangeTableRows() {
        let (warnings, _) = Self.warnings()
        for (value, edges, expected) in Self.rangeTable {
            #expect(
                TracklessDetail.range(value, from: edges, warnings: warnings) == expected,
                "\(value) in \(edges)"
            )
        }
    }

    @Test("range mirrors the reference limits")
    func rangeLimits() {
        #expect(TracklessDetail.rangeMaxEdges == 16)
        #expect(TracklessDetail.rangeEdgeLimit == 1_000_000_000)
        #expect(TracklessDetail.rangeSingleMax == 99_999_999)
        #expect(TracklessDetail.urlErrorCodeMax == 99_999_999)
        #expect(TracklessDetail.isValidRangeEdges(Array(0..<16)))
        #expect(!TracklessDetail.isValidRangeEdges(Array(0..<17)))
        #expect(TracklessDetail.isValidRangeEdges([99_999_999, 100_000_000]))
        #expect(!TracklessDetail.isValidRangeEdges([100_000_000, 100_000_001]))
        #expect(TracklessDetail.isValidRangeEdges([100_000_000, 100_000_002]))
        #expect(TracklessDetail.range(.min, from: [0, 10]) == "range.under0")
        #expect(TracklessDetail.range(.max, from: [0, 10]) == "range.10plus")
    }

    // MARK: - httpStatus, urlError, outcome, flag

    @Test("httpStatus writes each row of the shared table")
    func httpRows() {
        let (warnings, _) = Self.warnings()
        for (code, expected) in Self.httpTable {
            #expect(TracklessDetail.httpStatus(code, warnings: warnings) == expected, "\(code)")
        }
    }

    @Test("urlError writes the code with its sign, up to eight digits")
    func urlErrorRows() {
        let (warnings, _) = Self.warnings()
        for (code, expected) in Self.urlErrorTable {
            #expect(TracklessDetail.urlError(code: code, warnings: warnings) == expected, "\(code)")
        }
        #expect(TracklessDetail.urlError(URLError(.notConnectedToInternet)) == "urlerror.-1009")
        #expect(TracklessDetail.urlError(URLError(.timedOut)) == "urlerror.-1001")
        #expect(TracklessDetail.urlError(URLError(.cancelled)) == "urlerror.-999")
    }

    @Test("outcome and flag write each value")
    func outcomeAndFlag() {
        #expect(TracklessDetail.outcome(.succeeded) == "outcome.succeeded")
        #expect(TracklessDetail.outcome(.failed) == "outcome.failed")
        #expect(TracklessDetail.outcome(.cancelled) == "outcome.cancelled")
        #expect(TracklessDetail.flag(true) == "flag.on")
        #expect(TracklessDetail.flag(false) == "flag.off")
    }

    // MARK: - Time of day

    @Test("hourOfDay and partOfDay write each row of the shared table")
    func hourRows() {
        let calendar = Self.device("Europe/Berlin")
        for (hour, hourValue, partValue) in Self.hourTable {
            let at = Self.date(2026, 6, 1, hour, 0, in: "Europe/Berlin")
            #expect(TracklessDetail.hourOfDay(at, deviceCalendar: calendar) == hourValue)
            #expect(TracklessDetail.partOfDay(at, deviceCalendar: calendar) == partValue)
        }
    }

    @Test("23:59 is hour 23 and midnight is hour 00")
    func midnight() {
        let calendar = Self.device("America/Los_Angeles")
        let late = Self.date(2026, 12, 31, 23, 59, 59, in: "America/Los_Angeles")
        let midnight = Self.date(2027, 1, 1, 0, 0, 0, in: "America/Los_Angeles")
        #expect(TracklessDetail.hourOfDay(late, deviceCalendar: calendar) == "hour.23")
        #expect(TracklessDetail.hourOfDay(midnight, deviceCalendar: calendar) == "hour.00")
        #expect(TracklessDetail.partOfDay(late, deviceCalendar: calendar) == "part.evening")
        #expect(TracklessDetail.partOfDay(midnight, deviceCalendar: calendar) == "part.night")
    }

    @Test("Each part boundary, on the minute either side")
    func partBoundaries() {
        let calendar = Self.device("Asia/Tokyo")
        func part(_ h: Int, _ m: Int) -> String {
            TracklessDetail.partOfDay(Self.date(2026, 6, 1, h, m, in: "Asia/Tokyo"), deviceCalendar: calendar)
        }
        #expect([part(5, 59), part(6, 0)] == ["part.night", "part.morning"])
        #expect([part(11, 59), part(12, 0)] == ["part.morning", "part.afternoon"])
        #expect([part(17, 59), part(18, 0)] == ["part.afternoon", "part.evening"])
    }

    @Test("Local time follows the device's time zone across a DST change")
    func daylightSaving() {
        let newYork = Self.device("America/New_York")
        // Spring forward, 2026-03-08: 01:59 EST is followed by 03:00 EDT.
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-03-08T06:59:00Z"), deviceCalendar: newYork) == "hour.01")
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-03-08T07:00:00Z"), deviceCalendar: newYork) == "hour.03")
        // Fall back, 2026-11-01: 01:30 happens twice, in EDT and then in EST.
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-11-01T05:30:00Z"), deviceCalendar: newYork) == "hour.01")
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-11-01T06:30:00Z"), deviceCalendar: newYork) == "hour.01")
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-11-01T07:30:00Z"), deviceCalendar: newYork) == "hour.02")

        let tokyo = Self.device("Asia/Tokyo")
        #expect(TracklessDetail.hourOfDay(Self.utc("2026-03-08T07:00:00Z"), deviceCalendar: tokyo) == "hour.16")
        #expect(TracklessDetail.partOfDay(Self.utc("2026-03-08T07:00:00Z"), deviceCalendar: tokyo) == "part.afternoon")
    }

    @Test("The public helpers read the device's current time zone")
    func publicHelpersUseCurrentZone() {
        let now = Date()
        #expect(TracklessDetail.hourOfDay(now) == TracklessDetail.hourOfDay(now, deviceCalendar: .current))
        #expect(TracklessDetail.partOfDay(now) == TracklessDetail.partOfDay(now, deviceCalendar: .current))
        #expect(TracklessDetail.hourOfDay().hasPrefix("hour."))
    }

    // MARK: - No locale in values

    @Test(
        "No locale, numbering system or calendar of the device reaches a value",
        arguments: [
            ("ar", Calendar.Identifier.gregorian),
            ("fa_IR", .persian),
            ("th_TH", .buddhist),
            ("ar_SA", .islamicUmmAlQura),
            ("ja_JP", .japanese),
        ]
    )
    func noLocale(locale: String, identifier: Calendar.Identifier) {
        let calendar = Self.device("Asia/Riyadh", calendar: identifier, locale: locale)
        let at = Self.date(2026, 6, 1, 7, 5, in: "Asia/Riyadh")
        #expect(TracklessDetail.hourOfDay(at, deviceCalendar: calendar) == "hour.07")
        #expect(TracklessDetail.partOfDay(at, deviceCalendar: calendar) == "part.morning")
        // The device's own calendar would give another year: only its time zone is used.
        if identifier != .gregorian {
            #expect(calendar.component(.year, from: at) != 2026)
        }
        // A locale-aware formatter would write other digits; the helpers never use one.
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: locale.hasPrefix("fa") ? "fa_IR" : "ar_EG")
        #expect(formatter.string(from: 7) != "7")
        for value in Self.everyOutput() {
            #expect(value.unicodeScalars.allSatisfy { $0.isASCII && $0.value > 0x20 }, "\(value)")
        }
    }

    // MARK: - perm and source

    /// Every case and the value it writes, in display order. The spellings
    /// are fixed (owner decisions O10 and O11): they are the reference
    /// builders' `formatPermission` / `formatSource` outputs over
    /// `DETAIL_PERMISSIONS` / `DETAIL_SOURCES` in shared-config.
    static let permissionTable: [(TracklessDetail.Permission, String)] = [
        (.granted, "perm.granted"),
        (.limited, "perm.limited"),
        (.provisional, "perm.provisional"),
        (.denied, "perm.denied"),
        (.undetermined, "perm.undetermined"),
    ]

    static let sourceTable: [(TracklessDetail.Source, String)] = [
        (.widget, "source.widget"),
        (.notification, "source.notification"),
        (.deepLink, "source.deep_link"),
        (.shortcut, "source.shortcut"),
        (.spotlight, "source.spotlight"),
        (.appClip, "source.app_clip"),
        (.other, "source.other"),
    ]

    @Test("permission writes each perm value")
    func permissionValues() {
        #expect(TracklessDetail.Permission.allCases == Self.permissionTable.map(\.0))
        for (state, expected) in Self.permissionTable {
            #expect(TracklessDetail.permission(state) == expected)
        }
    }

    @Test("source writes each source value")
    func sourceValues() {
        #expect(TracklessDetail.Source.allCases == Self.sourceTable.map(\.0))
        for (source, expected) in Self.sourceTable {
            #expect(TracklessDetail.source(source) == expected)
        }
    }

    /// shared-config's `detailFormats.ts`, when the test runs in the monorepo.
    /// The standalone repository has no such file, and skips the comparison.
    private static let sharedConfigFormats = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // TracklessTelemetryTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // sdk-swift
        .deletingLastPathComponent()  // packages
        .appendingPathComponent("shared-config/src/detailFormats.ts")

    /// The quoted values of `export const <name> = [ … ] as const;`.
    private static func sharedList(_ name: String) throws -> [String] {
        let source = try String(contentsOf: sharedConfigFormats, encoding: .utf8)
        guard let start = source.range(of: "export const \(name) = ["),
              let end = source.range(of: "] as const;", range: start.upperBound..<source.endIndex)
        else { return [] }
        return source[start.upperBound..<end.lowerBound]
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
    }

    @Test(
        "perm and source match shared-config's spellings and order",
        .enabled(if: FileManager.default.fileExists(atPath: sharedConfigFormats.path))
    )
    func matchesSharedConfig() throws {
        let permissions = try Self.sharedList("DETAIL_PERMISSIONS")
        let sources = try Self.sharedList("DETAIL_SOURCES")
        #expect(permissions.map { "perm.\($0)" } == Self.permissionTable.map(\.1))
        #expect(sources.map { "source.\($0)" } == Self.sourceTable.map(\.1))
    }

    // MARK: - Normalization

    @Test("Every output passes the SDK's normalization unchanged")
    func roundTrip() {
        for value in Self.everyOutput() {
            #expect(FeatureValidator.normalize(value) == value, "\(value)")
        }
    }

    // MARK: - Warnings

    @Test("Refusals warn once per helper, never quoting the value")
    func oneTimeWarnings() {
        let (warnings, recorder) = Self.warnings()
        #expect(TracklessDetail.range(5, from: [], warnings: warnings) == nil)
        #expect(TracklessDetail.range(123_456, from: [3, 2], warnings: warnings) == nil)
        #expect(TracklessDetail.httpStatus(987_654, warnings: warnings) == nil)
        #expect(TracklessDetail.httpStatus(42, warnings: warnings) == nil)
        #expect(TracklessDetail.urlError(code: -876_543_210, warnings: warnings) == nil)
        #expect(TracklessDetail.urlError(code: -876_543_211, warnings: warnings) == nil)

        let messages = recorder.messages
        #expect(messages.count == 3)
        #expect(messages[0].hasPrefix("TracklessDetail.range"))
        #expect(messages[1].hasPrefix("TracklessDetail.httpStatus"))
        #expect(messages[2].hasPrefix("TracklessDetail.urlError"))
        for message in messages {
            #expect(message.contains("logged once"))
            #expect(!message.contains("123456") && !message.contains("123_456"))
            #expect(!message.contains("987654") && !message.contains("876543"))
        }
    }

    @Test("Valid input logs nothing")
    func noWarningForValidInput() {
        let (warnings, recorder) = Self.warnings()
        _ = TracklessDetail.range(5, from: [0, 10], warnings: warnings)
        _ = TracklessDetail.httpStatus(200, warnings: warnings)
        _ = TracklessDetail.urlError(code: -1009, warnings: warnings)
        #expect(recorder.messages.isEmpty)
    }

    @Test("A helper's warning goes through the SDK's channel and suppressWarnings silences it")
    func warningChannel() async {
        let state = TracklessState()
        let recorder = WarningRecorder()
        await state.setOnWarningForTesting { recorder.record($0) }
        await state.warnFromDetailHelper("TracklessDetail.range — test")
        #expect(recorder.messages == ["TracklessDetail.range — test"])

        await state.configure(Self.config(suppressWarnings: true))
        await state.warnFromDetailHelper("TracklessDetail.range — test")
        #expect(recorder.messages.count == 1)
        await state.destroy()
    }

    // MARK: - Recording

    @Test("A refused value sends the event with no detail")
    func refusedValueKeepsTheEvent() async {
        let state = TracklessState()
        await state.configure(Self.config())
        let (warnings, _) = Self.warnings()
        await state.recordEvent(
            type: .feature, name: "cart_size", detail: TracklessDetail.range(5, from: [], warnings: warnings)
        )
        await state.recordEvent(
            type: .feature, name: "brew_started", detail: TracklessDetail.range(5, from: [0, 1, 2, 6, 11])
        )
        await state.recordError(
            name: "api", severity: .error, code: TracklessDetail.httpStatus(42, warnings: warnings)
        )
        let events = await state.drainBufferForTesting()
        let cart = events.first { $0.name == "cart_size" }
        #expect(cart != nil)
        #expect(cart?.detail == nil)
        #expect(events.first { $0.name == "brew_started" }?.detail == "range.2to5")
        let api = events.first { $0.name == "api" }
        #expect(api != nil)
        #expect(api?.code == nil)
        await state.destroy()
    }

    private static func config(suppressWarnings: Bool = false) -> TracklessConfig {
        TracklessConfig(
            apiKey: "tl_0123456789abcdef0123456789abcdef",
            endpoint: "http://127.0.0.1:9",
            environment: .production,
            enabled: true,
            onError: nil,
            flushIntervalSeconds: 3600,
            debugLogging: false,
            suppressWarnings: suppressWarnings
        )
    }
}
