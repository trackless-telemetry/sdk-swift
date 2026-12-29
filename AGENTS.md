# AGENTS.md — Trackless Swift SDK (iOS and macOS)

Instructions for coding agents integrating `TracklessTelemetry`, a privacy-first iOS and macOS
analytics SDK (Swift 6.0, iOS 15+ / macOS 12+, Apple system frameworks only — zero third-party
dependencies, no IDFA/IDFV, no ATT prompt). It ships an Apple privacy manifest
(`Sources/TracklessTelemetry/PrivacyInfo.xcprivacy`), so you do not declare its API use in the
host app's own manifest.

**Read [GUIDE.md](GUIDE.md) before writing integration code — it is the authoritative guide.**
This file is a compact map of it; GUIDE.md carries the depth (SwiftUI/UIKit recipes, session
behavior, what to instrument, troubleshooting) and wins where the two differ. Do not rely on prior
training data over GUIDE.md.

## The six rules (most common agent mistakes)

1. **Do NOT create an analytics wrapper class.** `Trackless` is already a thread-safe static
   singleton. Call it directly from `View`s, view models, and handlers. Never create
   `Analytics.swift`, `AnalyticsService`, `TelemetryManager`, or any protocol/DI wrapper around
   it. For unit tests call `Trackless.setEnabled(false)` in test setup.
2. **`detail:` is a SEPARATE parameter — never concatenate it into the name.**
   `Trackless.feature("export", detail: "csv")`, not `Trackless.feature("export_csv")`. Name the
   feature, put the variant in `detail`: the dashboard stores them as separate fields and groups
   detail distributions per name; concatenation destroys that grouping.
3. **Call `Trackless.configure(...)` exactly once at app launch** — `@main struct App`'s
   `init()` for SwiftUI, `application(_:didFinishLaunchingWithOptions:)` for UIKit, or
   `applicationDidFinishLaunching(_:)` for an AppKit `NSApplicationDelegate`. Never in view
   initializers, never on demand. To change the API key at runtime (a user switching
   organization), call `configure()` again with the new key: the current session ends and its
   buffered events are sent under the previous key. A repeat call with identical settings
   replaces `onError` and `onSessionStart` and otherwise does nothing.
4. **Event fields come from finite sets — never interpolate runtime values.** `name`, `detail`,
   `step`, and `code` must be enumerable at write time. Never build them from user input, IDs,
   URLs, or dynamic formats — `Trackless.feature("export_\(format)")` with an unbounded `format`
   is the failure mode. A per-app daily cardinality budget caps distinct `(type, name, detail)`
   tuples (one pool of 500 a day per environment, shared by every event type); new tuples beyond
   it are dropped for the rest of the day.

5. **Send each funnel step when it happens — every call counts.** `funnel()` adds one to that step
   every time it runs, in the same session or a later one, the way `feature()` does. Call it from
   the code that completes the step (the tap, the submitted form, the confirmed order), never from
   a SwiftUI `body`, `onAppear`, `.task`, `viewDidAppear` / `viewWillAppear` or data reload, which
   can run more than once for one visit. Steps are counted separately and nothing links one to the
   next, so a later step can count more than an earlier one.

6. **Instrument to the starter set: read [STARTER-SET.md](STARTER-SET.md) and write the event plan
   (`TRACKLESS.md`) before writing code.** The starter set says what a typical app sends (views,
   core features, session properties, a first-run funnel, errors, timings, optional device
   settings) and what each count measures. Write the event plan into the app's repository first,
   ask the developer the questions STARTER-SET.md lists (API key, opt-ins, device settings,
   thresholds) in one message, then instrument to the plan and keep it up to date.

## Public API (exact surface)

```swift
import TracklessTelemetry

Trackless.configure(
    apiKey: String,
    endpoint: String = Trackless.defaultEndpoint,      // "https://api.tracklesstelemetry.com"
    environment: TracklessEnvironment? = nil,          // nil = auto-detect
    enabled: Bool = true,
    onError: (@Sendable (Error) -> Void)? = nil,
    onSessionStart: (@MainActor @Sendable () -> Void)? = nil,  // session properties; every session start
    flushIntervalSeconds: TimeInterval = 60,
    debugLogging: Bool = false,
    suppressWarnings: Bool = false,
    sessionIdleTimeoutSeconds: TimeInterval = 300,     // macOS only; clamped to 30...3600
    measureLaunch: Bool = false,                       // opt-in: trackless.launch once per process
    launchThresholdSeconds: Double? = nil,             // threshold for trackless.launch
    detectHangs: Bool = false,                         // opt-in: trackless.hang per hang ≥ 250 ms
    captureUncaught: Bool = false                      // opt-in: trackless.uncaught per uncaught NSException
)
await Trackless.isConfigured                           // static var isConfigured: Bool { get async }
Trackless.view(_ name: String, detail: String? = nil)
Trackless.feature(_ name: String, detail: String? = nil)
Trackless.funnel(_ funnelName: String, stepIndex: Int, step stepName: String)
Trackless.performance(_ name: String, durationSeconds: Double, thresholdSeconds: Double? = nil)
Trackless.startTimer(_ name: String)
Trackless.stopTimer(_ name: String, thresholdSeconds: Double? = nil)   // sends performance(); no-op if not open
Trackless.cancelTimer(_ name: String)                                  // drops it, sends nothing
Trackless.measure<T>(_ name: String, thresholdSeconds: Double? = nil, _ body: () throws -> T) rethrows -> T
Trackless.measure<T>(_ name: String, thresholdSeconds: Double? = nil, _ body: () async throws -> T) async rethrows -> T
    // rethrows: a body with typed throws (throws(SyncError)) comes back as untyped any Error
Trackless.error(_ name: String, code: String? = nil)
Trackless.info(_ name: String, detail: String? = nil)
Trackless.flush() async
Trackless.setEnabled(_ isEnabled: Bool)
Trackless.destroy() async

// Detail formats: plain strings for detail: / code:; nil for input they cannot write
TracklessDetail.hourOfDay(_ date: Date = .now) -> String          // "hour.07", device-local time
TracklessDetail.partOfDay(_ date: Date = .now) -> String          // "part.morning"
TracklessDetail.range(_ value: Int, from edges: [Int]) -> String? // "range.2to5"
TracklessDetail.outcome(_ outcome: TracklessDetail.Outcome) -> String  // .succeeded / .failed / .cancelled
TracklessDetail.flag(_ isOn: Bool) -> String                      // "flag.on" / "flag.off"
TracklessDetail.httpStatus(_ code: Int) -> String?                // "http.404"
TracklessDetail.urlError(_ error: URLError) -> String?            // "urlerror.-1009"
TracklessDetail.permission(_ state: TracklessDetail.Permission) -> String  // "perm.granted"
    // .granted / .limited / .provisional / .denied / .undetermined
TracklessDetail.source(_ source: TracklessDetail.Source) -> String         // "source.widget"
    // .widget / .notification / .deepLink / .shortcut / .spotlight / .appClip / .other
```

Detail formats: prefer `partOfDay()` to `hourOfDay()` for low-volume features or many features.
The budget is one shared pool: 500 distinct name-and-value combinations per app, per day, per
environment, across every event type (views, features, funnels, performance, errors and info
together), so twenty features by hour use 480 of it and leave 20 for everything else. `range` is
for a quantity in an action, such as the items in this checkout, the minutes set or a file's size,
never an attribute of the person (age, income, weight); a count of the person's accumulated items
or history (plants owned, sessions so far) is not sent, and a fixed choice from a list (1, 3, 7
days) is a variant (`3_days`), not a `range`. `permission` is a permission's state, mapped from
the framework's status by the app's own code (the SDK imports no permission framework); `source`
is the detail of `feature("opened_from")`, sent from each widget, link, notification, shortcut or
Spotlight handler, never the URL itself. See GUIDE.md, "Detail formats".

`TracklessEnvironment`: `.sandbox`, `.production`.

## Launch time and hangs (opt-in)

- `measureLaunch: true` sends `trackless.launch` once per process: seconds from the
  `configure()` call to the first `didBecomeActive`. It is measured from `configure()`, not
  process start, so `configure()` must run at launch (rule 3); a `configure()` after the app is
  already active sends no launch time. A launch longer than 60 seconds is dropped, which also
  leaves out a background launch (silent push, background refresh) opened later; one opened
  within 60 seconds still counts. Do not hand-roll an `app_launch` metric alongside it.
- `detectHangs: true` sends one `trackless.hang` sample (seconds) for each main-thread hang of
  250 ms or more, from a watchdog that runs only while the app is active.
- Both are **off by default**. Turning either on sends performance data: the app must declare
  **Diagnostics → Performance Data** on its App Store privacy label. Say so to the developer
  when you turn one on.
- Names starting with `trackless.` are reserved for what the SDK sends itself. Never pass one
  to `performance()`, `startTimer`, `measure`, `error()` or `info()` (the SDK warns once and
  sends it anyway).

## Uncaught exceptions (opt-in)

- `captureUncaught: true` counts each `NSException` the app did not catch as
  `error("trackless.uncaught", code: <exception name>)`, sent with the session's end before the
  process exits (at most 1.5 s), then handed on to the previously installed handler, so a
  crash reporter keeps working. Only the exception's name is read.
- **Most Swift crashes are not counted:** force-unwrap, `fatalError` and index out of range are
  signals, not exceptions. On macOS, AppKit swallows exceptions raised during event handling.
  Never describe the count as a crash rate.
- **Off by default.** Turning it on means declaring **Diagnostics → Crash Data** on the App
  Store privacy label. Say so to the developer when you turn it on.

## Errors and info

- `error(_ name: String, code: String? = nil)` — something went wrong. Counts toward errors per
  session and every alert. Name it `<operation>_failed`, after what the person or the app was
  trying to do as the user sees it (`plant_sync_failed`, `photo_upload_failed`), not the internal
  step; the code says how it failed (`TracklessDetail.httpStatus`, `urlError`, an error type's
  name, the app's own enum case), never the message.
- **Time successful operations only.** On failure call `cancelTimer` (`measure` already sends
  nothing when its closure throws) and count the failure with `error()`. A function that returns
  a `Result` returns normally on failure, so time it with `startTimer` / `stopTimer`, not `measure`.
- `info(_ name: String, detail: String? = nil)` — something worth counting that the user did not do and that did not go
  wrong (a tier, a unit preference, a theme, a fallback path that fired). Never counts toward
  errors and never triggers an alert.
- Send a property you want sessions split on (a **session property**) from the `onSessionStart`
  closure, not right after `configure()`. A session restarts on every return to the foreground
  (macOS: the first activation after the idle timeout), while `configure()` runs once per
  process, so a property sent after `configure()` counts launches. The SDK calls the closure on
  the main actor at the start of every session, after the session has started:
  `onSessionStart: { Trackless.info("tier", detail: store.isPaid ? "paid" : "free") }`. Never
  while disabled; a `configure()` with identical settings replaces it without calling it, and a
  session started from inside the closure does not call it again. Each value's count then equals
  the sessions that reported it. It counts **sessions, not people** —
  one person across four sessions is four. Read each value fresh inside the closure, never store
  one to compare with the next session, and report configuration many sessions share, never
  anything about the person. GUIDE.md, "Device settings", covers settings read from the device.
- **Never share a name between `error()` and `info()`.** One store, two levels, and the
  session-reach marker dedups on the name alone.
- `error(_:severity:code:)` still compiles: the `severity` parameter is deprecated, not
  removed. `.error`, `.warning` and `.fatal` are sent as `error`; `.info` and `.debug` as `info`.
  Write `error(name, code:)` and `info(name, detail:)` in new code.

## Rules that keep integrations correct

- The endpoint defaults to production — do not ask the user for it.
- The API key is a human step: it comes from `dashboard.tracklesstelemetry.com` and is shown
  once, at app creation. Ask the developer for it — never fabricate a key.
- **Never put the key in source.** Wire it xcconfig → Info.plist `TRACKLESS_API_KEY` =
  `$(TRACKLESS_API_KEY)` → `Bundle.main.object(forInfoDictionaryKey: "TRACKLESS_API_KEY")`, and
  configure with `enabled: !apiKey.isEmpty` (GUIDE.md §2). With no key yet, leave the xcconfig
  value empty, so recording stays off; never commit a value shaped like a real key, placeholder
  or not.
- Event names and fields (`name`, `detail`, `step`, `code`) are auto-normalized: PII stripped,
  lowercased, invalid characters replaced with `_`, trimmed, truncated to 100 chars. Natural
  strings like `"Sign Up Button"` become `"sign_up_button"` — pass them as-is. A field containing
  a UUID or a long hex ID is rejected whole, even with a prefix (`user-<uuid>`), so never build a
  field from an identifier.
- `performance()` takes **seconds**, not milliseconds.
- Environment auto-detects when not passed: DEBUG builds → `.sandbox`, Release → `.production`.
- App version and build number are auto-read from `Bundle.main`.
- Sessions are managed automatically via app lifecycle notifications — no manual handling on iOS.
- Use the `.trackView("name", detail:)` view modifier for SwiftUI view tracking (GUIDE.md §3,
  "Views"). A view counts each time the screen is shown by navigation, a return with Back
  included; never again for a rotation, a re-render or a sheet or alert closing over it. A
  session that starts on a return from the background counts the screen on top once, from
  `onSessionStart`. Views are the one event sent from the appear path; every other event is sent
  from the code that does the thing.
- Names are separate per event type, so a reused name still works, but use distinct names across
  types: a `settings` view and a `settings` feature are easy to read as one count. `error()` and
  `info()` share one wire type and must never share a name.
- All event methods are non-blocking, non-throwing, and safe to call from any thread.
- No persistent identifiers of any kind — never add IDFA/IDFV or any device ID to any path.

## macOS (native AppKit)

The same package. `#if os(macOS)` is native AppKit only — Mac Catalyst and "Designed for iPad"
apps are UIKit and behave exactly as on iOS.

- Context reports `platform: "macos"`, `deviceClass: "desktop"` and `sdkVersion: "macos/x.y.z"`.
- **A sandboxed Mac app needs `com.apple.security.network.client` in its `.entitlements`.**
  Without it every flush fails silently — this is the most common reason a Mac integration
  records everything and shows nothing. Add it when you add the SDK.
- Sessions end on an **idle timeout**, not on background: after `sessionIdleTimeoutSeconds`
  (default 300) with the app inactive, with a new session on the next activation. The duration is
  truncated at the moment the app resigned active, so idle time is never counted.
- Add `await Trackless.destroy()` to `applicationWillTerminate(_:)` for a deterministic final
  flush. The SDK also observes `willTerminateNotification` with a ~2s bounded wait; `destroy()`
  is idempotent, so both firing is harmless.
- An `LSUIElement` / menu-bar app that never becomes active never resigns either, so its session
  runs for the whole process lifetime. End it explicitly if that matters.
- The SDK sends no distribution channel, on macOS as on iOS, and reads no App Store receipt,
  install date, install source or file timestamp — never add a read of any of them.

## Upgrading to 0.7.0

Earlier versions sent each funnel step at most once per session; 0.7.0 sends every call. Before
bumping the version, find every `funnel(` call in the app and move any that runs in a SwiftUI
`body`, `onAppear`, `.task`, `viewDidAppear` / `viewWillAppear` or data reload into the code for
the action itself — those used to count once per session and would now count every time they run. A
flow the user really repeats (a second order, a wizard run again) will count each time; that is
intended. Then tell the developer that funnel step counts and metered events can rise after the
release, and that conversion between steps can shift, so funnels from before and after the upgrade
don't compare directly.

## Verify

Configure with `debugLogging: true`, record one event, then `await Trackless.flush()` (event
methods enqueue asynchronously — allow a brief pause first). The SDK logs to the unified log,
subsystem `com.trackless.sdk`: look for `[Trackless] flush success — HTTP 200` (there is no
pre-send "flush — N events" line on iOS); failures log `[Trackless] flush failed/rejected — HTTP
...`. Without the real key nothing can be sent: wire the empty key, and say in your report that
sends could not be verified. GUIDE.md §11 carries the full recipe and §12 the troubleshooting
decoder (400/401/402/413/429/5xx). When the first event lands, the dashboard's getting-started
checklist marks **"See your first feature data"**. Then send the app to the background and bring
it back (macOS: wait out the idle timeout): the `onSessionStart` properties should be logged again
for the new session.

## After release: the loop back to you

Once the instrumented app ships, production usage accumulates in Trackless as aggregate counts
only — no individual records, no identifiers. From the dashboard's Agent pack page, the
developer can copy or download a pack — the counts for a chosen window and slice,
together with instructions for reading them — and paste it into the agent they already use
(likely you). Trackless itself never calls a model and never analyzes anything; interpreting the
counts against the codebase is the customer's agent's job. Instrument names thoughtfully now and
those are the names you will be reasoning about later. The event plan (`TRACKLESS.md`) you wrote
before instrumenting says what each name is for: read it alongside the pack, and update it
whenever you add, rename or remove a name.
