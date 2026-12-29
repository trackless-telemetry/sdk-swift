# The Trackless starter set: the events a new app sends

This file is for a coding agent adding Trackless to an app. [GUIDE.md](GUIDE.md) and [AGENTS.md](AGENTS.md), beside this file, say how to call the SDK. This file says what to call it for: the views, features, funnels, errors, info and timings that most apps send, the device settings an app may add, and how to agree them with the developer before writing code.

**It needs SDK 0.8.0 or later.** The `onSessionStart` hook and the `TracklessDetail` helpers, `perm` and `source` included, arrived in 0.8.0.

**The starter set is where to start, not all there is to send.** It covers the questions nearly every app has. Add the app's own events on top of it, under the same rules. Use the app's own words for its screens and actions: every name in this file is an example.

**It says what to send and what each count measures, never whether a count is good, what it should be, or what to change.** Trackless reports counts and leaves the judgment to the developer, and to the agent they choose to read a context pack. So does this file.

Platform code is short and appears where a rule needs it: Swift (iOS and macOS), Kotlin (Android) and TypeScript (web). Everything else applies to all three.

---

## 1. The procedure

Do these in order. Do not write instrumentation code before step 3 is answered.

1. **Survey the app.** Read its screens and routes, its main actions, its network and persistence layers, its permission prompts, its widget, notification and link handlers, and any purchase code. Decide the app type (§3.9). If unsure, ask the developer in step 3.
2. **Write the event plan** (§9) into the app's repository: every name you intend to send, its values, where in the code it is sent and the question it answers.
3. **Ask the developer, in one message:**
   - for the API key. Never invent one.
   - whether to turn on each opt-in (§3.8), with the store label row each one adds
   - which device settings to send (§5), with your proposal. Propose `device_model` and `memory` only if the developer asks which devices the app runs on.
   - whether the thresholds you proposed for each timing (§3.7) are right
   - whether anything in the plan should be left out
4. **Instrument to the plan.** Use the GUIDE's recipes for the platform, the `onSessionStart` hook (§4) and the `TracklessDetail` helpers. Update the plan if the code forces a change.
   - **Never put the key in source.** Read it from the build's configuration: an `.xcconfig` file through Info.plist's `TRACKLESS_API_KEY` on Apple platforms, `local.properties` through `BuildConfig` on Android, `import.meta.env.VITE_TRACKLESS_API_KEY` (or the framework's equivalent) on the web. Keep the file that holds the key out of version control. The examples in §4 show the wiring.
   - **No key yet?** Wire the configuration with an empty value, and configure with `enabled` set to false while the key is empty, so nothing is recorded. Never commit a value shaped like a real key, a `tl_` placeholder included.
5. **Verify in sandbox.** Configure with `debugLogging` on and follow the GUIDE's "Verify the Integration" section. Then send the app to the background (on the web, hide the page) and bring it back once: the session properties should be sent again for the new session.
   - macOS only: a new session starts only after the idle timeout, so wait it out or lower `sessionIdleTimeoutSeconds` while testing.
   - Verifying sends needs the real key. Without it, say in your report that the sends could not be verified, and how the developer can check them once the key is in.
6. **Report the store label rows** the plan implies (§10): the App Store and Google Play labels. Web apps have none, but the site's privacy notice lists the same things. Without this step the developer finds out at App Review or in the Play Console.

---

## 2. Already automatic

The SDK sends these by itself. Do not add them.

- **Sessions:** starts, duration, and events per session. Never send a `session_start`, `app_open` or `app_launch` feature.
- **Context on every count:** app version, platform, OS version, device class (phone, tablet, desktop), region and language.
- **Weekday:** detail pages show the average count for each weekday, worked out from the stored daily counts (for ranges of 14 to 90 days). Never send a day-of-week detail.

---

## 3. The starter set

**One name, one meaning.** Names are separate for each event type, so the same name in two types still counts apart. Use one name across types only when it means the same thing in both, such as an `onboarding` view for the onboarding screen and an `onboarding` funnel for that flow; otherwise give each type its own names. `error()` and `info()` share one wire type: never use one name for both.

### 3.1 Views: every place a person can be

- One `view()` for each top-level screen, tab, route, or destination sheet (settings, paywall, each onboarding page).
- No view for confirmations, alerts, menus or passing popovers.
- `detail` only for a bounded sub-place, such as a settings section or a tab within a screen. Never an item's ID or title.
- **A view counts each time the screen is shown by navigation**, including a return to it with Back. That is intended.
- **It does not count again** when the device rotates or the configuration changes, when the UI recomposes or re-renders (a React StrictMode re-run included), or when a dialog or sheet closes over it.
- After a return from the background, which starts a new session, the current screen counts once in the new session.
- Views are sent from the appear or navigation path, with the guards above. The GUIDE has the recipe for each platform: SwiftUI `.trackView` (`viewDidAppear` in UIKit); in Compose an explicit map from destination to name, with `hasRoute` for type-safe routes and dialog destinations skipped (a guarded `onStart` for Activities without Navigation); a route `handle` read in the root layout in React Router; the route name in Vue Router. Follow it.
- The GUIDE's recipe keeps the screen last counted in memory (`ShownScreens` on Apple platforms and Android, a module-level `lastView` on the web) and counts it once more from the `onSessionStart` hook in each later session, because no navigation or appear callback runs on a return from the background. Put that call first in the hook (§4). §7's rule against the appear path is about the other event types.
- **On the web, use the router recipe, not `autoScreenTracking`.** That option names a view by joining the URL's path segments with `_`, replacing only long numeric and long hex segments, so `/plants/42` becomes `plants_42` and `/u/alice` becomes `u_alice`. Together with a router recipe it counts every view twice.

**Answers:** which screens people reach, and how many screens a session reaches.

### 3.2 Core features: what the app is for

- 3 to 10 `feature()` names for the actions that are the app's reason to exist: brew started, recipe saved, invoice sent, workout logged.
- Plus the common secondary actions the app has: share, export, search, import, undo, a setting changed.
- **One detail per call, chosen for the question it answers:**
  - a variant from a fixed set: `export` with `csv` or `pdf`
  - or how it ended, with `TracklessDetail.outcome()` (`outcome.succeeded`, `outcome.failed`, `outcome.cancelled`), when the action has no variant and a person can abandon it. The outcome gives the share of attempts that succeeded, failed or were cancelled; `error()` gives the failures by code (§3.5). Send both for one operation only when you want both the share and the codes.
  - or a quantity in this action, with `TracklessDetail.range()` (minutes set, items in this export). Never an attribute of the person.
- **A choice from a fixed list of numbers is a variant, not a range:** a reminder every 1, 2, 3, 7, 14 or 30 days is `3_days`.
- **A count of the person's own items or history is not a quantity to send:** plants owned, recipes saved so far, sessions so far. It grows with one person's use and splits counts by their history (§7).
- `search` sends no query text. Its detail, if any, is a range of result counts or an outcome.
- Time of day only where "when" is the question, such as a daily-habit app's core action. Use `TracklessDetail.partOfDay()`. Keep `hourOfDay()` to one or two features at most (§8).
- **Opened from outside the app:** if the app has widgets, notifications, links, shortcuts or Spotlight results, send `feature("opened_from")` from each handler, with a `source` detail (not on the web: §6.2).

**Answers:** which core actions people use, how often per session, and how often people come in through a widget, a notification or a link.

### 3.3 Session properties

- In the `onSessionStart` hook (§4), one `info()` per property that splits sessions usefully: the plan (`free`, `trial`, `paid`), or a setting of the app's own that changes what people see (units, sync on or off as a `flag`).
- Device settings and permission states are session properties too (§5, §6.1).
- Never anything about the person: no age, gender, income, health, account age, or location beyond the automatic region.

**Answers:** what share of sessions run on each plan or setting. It counts sessions, not people.

### 3.4 First-run funnel, and one core-flow funnel

- **`onboarding`, only for an app that already has a first-run flow of its own.** One step per first-run screen, each sent from that screen's completion code. It ends at the flow's last screen, or, when the flow leads straight into the app's main job, at the first use of a core feature reached from that flow in the same session. The app knows that from memory only, such as a flag set while the flow is on screen that lasts as long as the process.
- **An app with no first-run screens sends no `onboarding` funnel.** Say so in the plan. Never add storage, or work it out from the app's own records, to know "first run" or "first use" for analytics (§7).
- If the app's main job has several steps (compose, preview, send; cart, checkout, paid), one funnel for it.
- Send each step from the code that completes it: the tap, the granted permission, the confirmed order. Never from a view body, an appear handler, a mount effect or a data reload.
- A flow entered through a route (a link, a tab) has no "opened" step: its first view stands in for it.
- **Every call counts.** Back then Next counts a step again. Steps are counted separately and nothing links one to the next, so a later step can count more than an earlier one.

**Answers:** how often each step of first run, and of the main job, is completed.

### 3.5 Errors: every failure a person sees or pays for

- An `error()` at each catch site where the person sees a failure or loses work: network requests, saving and loading, decoding, purchases and restores, sync.
- **Name it `<operation>_failed`,** where the operation is what the person or the app was trying to do, as the person sees it: `recipe_sync_failed`, `photo_upload_failed`. Not the internal step that failed (`http_request_failed`, `db_write_failed`): the code says how it failed.
- Take the code from a fixed set: `TracklessDetail.httpStatus()` (`http.503`), `TracklessDetail.urlError()` on Swift (`urlerror.-1009`), an exception class name, or the app's own enum case. Never the error message, a URL or a file path.
- An exception class name is obfuscated in a release build that renames classes: Android R8 renames the app's own classes unless they are kept, so `e.javaClass.simpleName` arrives as `a` or `b`; a minified web build can do the same to the app's own error classes. Prefer the app's own enum case there, or keep the classes. Platform classes such as `IOException` keep their names.
- A failure the app recovers from without the person noticing (a retry that worked, a fallback path) is `info()`, not `error()`. Errors per session and the alerts then keep meaning "something went wrong for a person".
- Never use one name for both `error()` and `info()`.

**Answers:** what fails, how often per session, and how that differs from one version to the next. The dashboard's What broke band, the error alerts and the Versions page are built on these counts.

### 3.6 Info beyond session properties

`info()` is also for something worth counting that the person did not do and that did not go wrong: a fallback path that fired, a cache that was rebuilt. Send it where it happens. Session properties (§3.3) are the other use.

### 3.7 Performance: the waits a person feels

- 1 to 3 `performance()` timings for the waits that matter: the main content loading, the core operation (an export, a sync, a search), a paywall or checkout loading. `startTimer` / `stopTimer` and `measure` are in the GUIDE.
- Each with a `thresholdSeconds` where the wait starts to feel slow. Propose one; the developer confirms it in step 3.
- **Time successful operations only.** On failure, call `cancelTimer`, or let `measure` drop the throw (it sends nothing when the body throws or its promise rejects). A function that returns a result type instead of throwing must be timed explicitly, with `startTimer`, then `stopTimer` on success and `cancelTimer` on failure, so a failure's time is never recorded. Failures are counted by `error()` (§3.5).
- Not cold start. That is the `measureLaunch` opt-in (§3.8). Never hand-roll an `app_launch` or `page_load` metric.

**Answers:** how long the waits people feel take, and how many exceed the threshold, by version and platform.

### 3.8 Opt-ins: ask, never assume

Three `configure()` options are off by default, and stay off unless the developer says yes in step 3. Each changes what the app declares.

| Option            | Sends                                                                | App Store label                | Play Data safety                       |
| ----------------- | -------------------------------------------------------------------- | ------------------------------ | -------------------------------------- |
| `measureLaunch`   | `trackless.launch`, one launch time per process (web: per page load) | Diagnostics → Performance Data | App info and performance → Diagnostics |
| `detectHangs`     | `trackless.hang`, one sample per main-thread stall ≥ 250 ms          | Diagnostics → Performance Data | App info and performance → Diagnostics |
| `captureUncaught` | `trackless.uncaught`, a count of uncaught exceptions by name         | Diagnostics → Crash Data       | App info and performance → Crash logs  |

On the web there is no store label. If the developer's privacy notice lists what is measured, it needs the item added.

When you ask about `captureUncaught`, give the developer its limits on their platform, from the GUIDE. The count is never a crash rate.

- **Apple platforms:** most Swift crashes (force-unwrap, `fatalError`, index out of range) are signals, not exceptions, and are not counted.
- **Android:** ANRs and native (NDK) crashes are not counted, and with R8 the app's own exception classes arrive obfuscated unless they are kept.
- **Web:** opaque cross-origin "Script error." events and errors from browser-extension scripts are skipped, and a minified build can rename the app's own error classes.

### 3.9 Extras by app type

Each type adds a few items to the starter set. These are short lists, not a second starter set.

| App type                                                       | Extras                                                                                                                                                                                                                                                                       |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Content or reader** (news, recipes, courses)                 | item opened (detail: a category from a fixed set, never the item), item finished, saved or bookmarked, a `range` of reading or watching minutes                                                                                                                              |
| **Tool or creation** (editors, notes, trackers)                | create, save (with `outcome`), export (variant), undo, template used (fixed set)                                                                                                                                                                                             |
| **Commerce or subscription** (anything with a paywall or cart) | the paywall view with its in-app trigger as detail, from a fixed set (`onboarding`, `locked_feature`, `settings`), never a link or campaign; a purchase funnel (shown, started, completed); restore; `purchase_failed` with the store's code; the plan as a session property |
| **Utility or calculator**                                      | the calculation run (mode as detail), result copied or shared, `partOfDay()` if people use the app daily                                                                                                                                                                     |
| **Game**                                                       | level or round started (the level as detail, when levels are a fixed set) and finished (with `outcome`), never how far one person has progressed; settings such as sound as a `flag`                                                                                         |
| **Web app** (signed-in software)                               | route views, the sign-in and sign-up funnels, the app's core actions, client errors with `http.` codes; no referrer or campaign parameters (§7)                                                                                                                              |
| **Website** (marketing, docs)                                  | page views, a sign-up or contact funnel, outbound and download clicks as features with a fixed detail; no referrer or campaign parameters (§7)                                                                                                                               |

---

## 4. Session properties and `onSessionStart`

**A new session starts every time the app comes back.** On iOS and Android that is each return to the foreground. On macOS it is the first activation after the idle timeout. On the web it is each time the page becomes visible again. `configure()` runs once per process or page load, so a property sent right after `configure()` is counted once per launch, not once per session.

**Send session properties in the `onSessionStart` hook.** The SDK calls it at the start of every session: at `configure()`, on each return, after a `configure()` with changed settings, and after `setEnabled(true)`. Then each value's count equals the number of sessions that reported it.

- A repeat `configure()` with identical settings replaces `onError` and `onSessionStart` and otherwise does nothing: it starts no session and does not call the hook.
- It is called on the main thread, because most device settings are read from UI objects.
- Events sent inside it are counted in the new session.
- It is not called while the SDK is disabled.
- The SDK keeps the closure, never the values. Read each value fresh inside it, so a setting changed between sessions is counted correctly.
- **Read only current state.** Never store a value to compare with the next session.
- Keep the hook short. On Android and the web an exception thrown inside it is caught and never breaks the SDK; do not rely on that. (The Swift closure cannot throw.)
- Call `configure()` once, at launch, as the GUIDE says. The hook is how a launch-time call covers every session.

The key comes from the build's configuration, never from source (§1, step 4). Each example records nothing while the key is empty.

**Swift** (`onSessionStart: (@MainActor @Sendable () -> Void)?`):

```swift
// Secrets.xcconfig, the target's base configuration, kept out of version control:
//   TRACKLESS_API_KEY = <the key, or empty>
// Info.plist:  <key>TRACKLESS_API_KEY</key> <string>$(TRACKLESS_API_KEY)</string>
@main
struct BrewTimerApp: App {
    init() {
        let apiKey = Bundle.main.object(forInfoDictionaryKey: "TRACKLESS_API_KEY") as? String ?? ""
        Trackless.configure(apiKey: apiKey, enabled: !apiKey.isEmpty, onSessionStart: {
            ShownScreens.sessionStarted()   // the screen on top, after a return (GUIDE, "Views")
            Trackless.info("tier", detail: Purchases.shared.isPaid ? "paid" : "free")
            Trackless.info("units", detail: Settings.shared.units.rawValue)   // "metric" | "imperial"
            // The device settings the developer chose in step 3 (§5), and only those
            sendSessionTime()
            sendAppearance()
            sendTextSize()
            sendNotificationsPermission()
        })
    }
    // ...
}
```

**Kotlin** (`onSessionStart: (() -> Unit)?` the last field of `TracklessConfig`):

```kotlin
// local.properties, kept out of version control:  TRACKLESS_API_KEY=<the key, or empty>
// app/build.gradle.kts reads it into BuildConfig (the GUIDE's "The API key" section):
//   import java.util.Properties   // at the top of the file, above plugins { }
//   android {
//       val localProps = Properties().apply {
//           rootProject.file("local.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
//       }
//       val tracklessKey = localProps.getProperty("TRACKLESS_API_KEY")
//           ?: System.getenv("TRACKLESS_API_KEY")   // a CI build sets it as a secret
//           ?: ""
//       defaultConfig {
//           buildConfigField("String", "TRACKLESS_API_KEY", "\"$tracklessKey\"")
//       }
//       buildFeatures {
//           buildConfig = true   // AGP 8 and later generate no BuildConfig without it
//       }
//   }
class BrewTimerApp : Application() {
    override fun onCreate() {
        super.onCreate()
        val apiKey = BuildConfig.TRACKLESS_API_KEY
        Trackless.configure(
            context = this,
            config = TracklessConfig(
                apiKey = apiKey,
                enabled = apiKey.isNotEmpty(),
                onSessionStart = {
                    ShownScreens.sessionStarted()   // the screen on top, after a return (GUIDE, "Views")
                    Trackless.info("tier", if (Billing.isPaid) "paid" else "free")
                    Trackless.info("units", Settings.units)   // "metric" | "imperial"
                    // The device settings the developer chose in step 3 (§5), and only those
                    sendSessionTime()
                    sendAppearance(this@BrewTimerApp)
                    sendTextSize(this@BrewTimerApp)
                    sendNotificationsPermission(this@BrewTimerApp)
                },
            ),
        )
    }
}
```

**TypeScript** (`onSessionStart?: () => void` in the config object):

```typescript
import { Trackless } from "@trackless-telemetry/sdk-web";

import { lastView } from "./Layout"; // the GUIDE's React Router recipe ("Views")

// .env.local, kept out of version control: VITE_TRACKLESS_API_KEY=<the key, or empty>
const apiKey = import.meta.env.VITE_TRACKLESS_API_KEY ?? "";
let firstSession = true;

Trackless.configure({
  apiKey,
  enabled: Boolean(apiKey), // nothing is recorded or sent until the key is set
  onSessionStart: () => {
    // The screen on top, in every session after the first (GUIDE, "Views")
    if (firstSession) firstSession = false;
    else if (lastView) Trackless.view(lastView);
    Trackless.info("tier", account.isPaid ? "paid" : "free");
    // The device settings the developer chose in step 3 (§5), and only those
    sendSessionTime();
    sendAppearance();
    sendNotificationsPermission();
  },
});
```

---

## 5. Device settings (optional)

A device setting is a session property the app reads from the device: its appearance, its text size, Low Power Mode. Each is one `info()` in the `onSessionStart` hook, read by the app's own code at that moment. Propose the rows that fit the app in step 3, and send only the ones the developer picks. None is part of the core starter set.

**Why the app sends them and the SDK doesn't.** The SDK's automatic context is part of every stored count's key, so each new context field would multiply the rare combinations. The SDK also collects none of the high-entropy values a fingerprint is built from (the exact model, the screen resolution, the full user agent). A device setting the app sends is different: each setting is stored as its own count, never in a row with another. Where a day's slice of the automatic context holds only one session, though, every setting's count in that slice is 1 and all of them came from that session, so read together they describe its device. The more settings an app sends, the fuller that description. Send only the rows the developer wants to read.

| Name                | Values                                                              | iOS / macOS                                                                                         | Android                                                 | Web                                |
| ------------------- | ------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------- | ---------------------------------- |
| `session_time`      | `part.*` from `TracklessDetail.partOfDay()`, never `hourOfDay()`    | yes                                                                                                 | yes                                                     | yes                                |
| `appearance`        | `light`, `dark`                                                     | the window's `userInterfaceStyle`; macOS: `effectiveAppearance`                                     | `Configuration.uiMode` night bits                       | `prefers-color-scheme` media query |
| `text_size`         | `smaller`, `default`, `larger`                                      | `preferredContentSizeCategory` against `.large`; every accessibility size is `larger`. Not on macOS | `Configuration.fontScale` against 1.0                   | not sent                           |
| `low_power`         | `flag.on`, `flag.off`                                               | `ProcessInfo.processInfo.isLowPowerModeEnabled`                                                     | `PowerManager.isPowerSaveMode`                          | not sent                           |
| `clock_24h`         | `flag.on`, `flag.off`                                               | the locale's `j` hour template                                                                      | `DateFormat.is24HourFormat(context)`                    | not sent                           |
| `size_class`        | iOS: `compact`, `regular`; Android: `compact`, `medium`, `expanded` | the window's horizontal size class. Not on macOS                                                    | the display's width class from `screenWidthDp`          | not sent                           |
| `<what>_permission` | `perm.*` (§6.1)                                                     | the framework's authorization status                                                                | `checkSelfPermission` or the manager's own check        | the Permissions API                |
| `device_model`      | the GUIDE's recipe                                                  | the GUIDE's recipe                                                                                  | the GUIDE's recipe: a short list of models plus `other` | not sent                           |
| `memory`            | `range.*` over total RAM in GB, edges `[0, 2, 3, 4, 6, 8, 12, 16]`  | not sent (the model implies it)                                                                     | `ActivityManager.MemoryInfo.totalMem`                   | not sent                           |

**Rules:**

- **Send each device setting only as its own `info()` in the hook.** Never as another event's detail and never inside a name (`export_dark`, `recipe_load_low_power`).
- **Read at the start of the session.** A setting changed during a session counts from the next session on.
- **`session_time` is a part of the day, never an hour.** An hour on every session would split every session's counts 24 ways, leaving many cells that hold a single session.
- **`appearance` is what the device shows now,** not the app's own theme setting. An app with its own theme picker sends that choice as a separate session property, under another name.
- **The web sends `session_time`, `appearance` and permission states, nothing else from this section.** Text size, the clock, the viewport and hardware values are classic browser fingerprinting inputs.
- **`device_model` and `memory` are optional even here.** They have the longest tails of values. The GUIDE's "Reporting the device model" section explains the model recipe and what it changes in the app's own disclosures.
- **Text size has three values on purpose.** Every accessibility size counts as `larger`. A separate accessibility value would point to low vision.
- **One small function per setting.** The code below has one for each row. The hook calls only the ones the developer chose (§4); copy only those. `device_model` and `memory` only when the developer asked for them.

**Swift (iOS):**

```swift
import UIKit
import UserNotifications
import TracklessTelemetry

// configure() can run before a window exists; fall back to the current traits then.
@MainActor
func currentTraits() -> UITraitCollection {
    let window = UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow }
        .first
    return window?.traitCollection ?? UITraitCollection.current
}

@MainActor
func sendSessionTime() {
    Trackless.info("session_time", detail: TracklessDetail.partOfDay())
}

// Before the first window exists, the fallback traits can be .unspecified (iOS 17 and later):
// send nothing for that session rather than guess "light".
@MainActor
func sendAppearance() {
    let appearance: String
    switch currentTraits().userInterfaceStyle {
    case .dark: appearance = "dark"
    case .light: appearance = "light"
    default: return
    }
    Trackless.info("appearance", detail: appearance)
}

@MainActor
func sendTextSize() {
    let category = currentTraits().preferredContentSizeCategory
    let size: String
    if category == .large || category == .unspecified {
        size = "default"
    } else if category.isAccessibilityCategory {
        size = "larger"
    } else {
        size = category < .large ? "smaller" : "larger"
    }
    Trackless.info("text_size", detail: size)
}

@MainActor
func sendSizeClass() {
    Trackless.info("size_class", detail: currentTraits().horizontalSizeClass == .regular ? "regular" : "compact")
}

@MainActor
func sendLowPower() {
    Trackless.info("low_power", detail: TracklessDetail.flag(ProcessInfo.processInfo.isLowPowerModeEnabled))
}

@MainActor
func sendClock24h() {
    let hours = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
    Trackless.info("clock_24h", detail: TracklessDetail.flag(hours.contains("H") || hours.contains("k")))
}

// The status arrives asynchronously, usually within milliseconds. If the app is sent to the
// background before it arrives, the value is still sent, but after that session has ended.
@MainActor
func sendNotificationsPermission() {
    Task {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let state: TracklessDetail.Permission = switch status {
        case .authorized: .granted
        case .provisional: .provisional
        case .ephemeral: .limited
        case .denied: .denied
        default: .undetermined
        }
        Trackless.info("notifications_permission", detail: TracklessDetail.permission(state))
    }
}
```

**Swift (macOS, native AppKit):** `sendSessionTime()` and `sendLowPower()` are as on iOS. Text size and size class have no macOS equivalent and are not sent.

```swift
@MainActor
func sendAppearance() {
    let dark = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    Trackless.info("appearance", detail: dark ? "dark" : "light")
}
```

**Kotlin:**

```kotlin
import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import android.os.PowerManager
import android.text.format.DateFormat
import com.tracklesstelemetry.sdk.Trackless
import com.tracklesstelemetry.sdk.TracklessDetail
import kotlin.math.ceil

fun sendSessionTime() {
    Trackless.info("session_time", TracklessDetail.partOfDay())
}

fun sendAppearance(context: Context) {
    val uiMode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
    Trackless.info("appearance", if (uiMode == Configuration.UI_MODE_NIGHT_YES) "dark" else "light")
}

fun sendTextSize(context: Context) {
    val scale = context.resources.configuration.fontScale
    Trackless.info("text_size", when {
        scale < 0.99f -> "smaller"
        scale > 1.01f -> "larger"
        else -> "default"
    })
}

// From the Application context this is the display's width, not a split-screen window's.
fun sendSizeClass(context: Context) {
    val width = context.resources.configuration.screenWidthDp
    Trackless.info("size_class", when {
        width < 600 -> "compact"
        width < 840 -> "medium"
        else -> "expanded"
    })
}

fun sendClock24h(context: Context) {
    Trackless.info("clock_24h", TracklessDetail.flag(DateFormat.is24HourFormat(context)))
}

fun sendLowPower(context: Context) {
    val power = context.getSystemService(PowerManager::class.java) ?: return
    Trackless.info("low_power", TracklessDetail.flag(power.isPowerSaveMode))
}

fun sendNotificationsPermission(context: Context) {
    val notifications = context.getSystemService(NotificationManager::class.java) ?: return
    val state =
        if (notifications.areNotificationsEnabled()) TracklessDetail.Permission.GRANTED
        else TracklessDetail.Permission.DENIED
    Trackless.info("notifications_permission", TracklessDetail.permission(state))
}

// Only when the developer asked for memory. totalMem is a little under the advertised size, so round up.
fun sendMemory(context: Context) {
    val activities = context.getSystemService(ActivityManager::class.java) ?: return
    val memory = ActivityManager.MemoryInfo()
    activities.getMemoryInfo(memory)
    val gigabytes = ceil(memory.totalMem / 1e9).toInt()
    Trackless.info("memory", TracklessDetail.range(gigabytes, listOf(0, 2, 3, 4, 6, 8, 12, 16)))
}
```

**TypeScript:**

```typescript
import { Trackless, TracklessDetail } from "@trackless-telemetry/sdk-web";

function sendSessionTime(): void {
  Trackless.info("session_time", TracklessDetail.partOfDay());
}

function sendAppearance(): void {
  const dark = window.matchMedia("(prefers-color-scheme: dark)").matches;
  Trackless.info("appearance", dark ? "dark" : "light");
}

// Notifications: Notification.permission, read at once. Its "default" means not asked yet (or the
// prompt was dismissed), which is perm.undetermined. Not every browser has it (Safari on iOS only
// in a web app added to the Home Screen).
function sendNotificationsPermission(): void {
  if (!("Notification" in window)) return;
  const state = Notification.permission === "default" ? "undetermined" : Notification.permission;
  Trackless.info("notifications_permission", TracklessDetail.permission(state));
}

// Any other permission the app asks for: the Permissions API, which answers a moment later.
// Some browsers lack the API or the name.
function sendLocationPermission(): void {
  navigator.permissions
    ?.query({ name: "geolocation" })
    .then((status) => {
      Trackless.info("location_permission", TracklessDetail.permission(status.state));
    })
    .catch(() => {});
}
```

---

## 6. `perm` and `source`

Two detail formats for the starter set. Like every format in the GUIDE's "Detail formats" section, each is a plain string with a fixed set of values, and the dashboard shows a name in its format's chart only when every value it sent has that format. Use the helpers, so the spelling is always right.

### 6.1 `perm`: a permission's state

| Value               | Means                                                                          | Swift           | Kotlin    | TypeScript                                            |
| ------------------- | ------------------------------------------------------------------------------ | --------------- | --------- | ----------------------------------------------------- |
| `perm.granted`      | Full access                                                                    | `.granted`      | `GRANTED` | `"granted"`                                           |
| `perm.limited`      | Partial access: approximate location, selected photos, ephemeral notifications | `.limited`      | `LIMITED` | not sent                                              |
| `perm.provisional`  | iOS quiet notifications                                                        | `.provisional`  | not sent  | not sent                                              |
| `perm.denied`       | Refused, or turned off in Settings                                             | `.denied`       | `DENIED`  | `"denied"`                                            |
| `perm.undetermined` | The app has not asked yet                                                      | `.undetermined` | not sent  | `"undetermined"`, or the Permissions API's `"prompt"` |

- Write it with `TracklessDetail.permission(...)`: `TracklessDetail.permission(.granted)` in Swift, `TracklessDetail.permission(TracklessDetail.Permission.GRANTED)` in Kotlin, `TracklessDetail.permission("granted")` in TypeScript. The web helper takes one of the five names or a `PermissionState` as the Permissions API returns it (`"prompt"` becomes `perm.undetermined`), and returns `null` for anything else, such as `Notification.permission`'s `"default"`: map that to `"undetermined"` first.
- **The SDK imports no permission framework.** The app reads the status and maps it. The GUIDE's "Detail formats" section has the mapping table for each platform's common permissions. On the web, read notifications with `Notification.permission` and any other permission with `navigator.permissions.query` (§5).
- **Android cannot tell "not asked yet" from "denied"** without the app's own record, so it sends `granted`, `limited` and `denied` only.
- **Send it as a session property**, one name per permission the app depends on: `notifications_permission`, `location_permission`, `photos_permission`.

**Answers to the prompt itself** are a separate feature, `notifications_prompt` (never the session property's name), sent from the code that receives the answer, **and only when the system prompt was actually shown**. Otherwise every later tap on a reminder switch would count as an answer.

- **Apple:** the prompt shows only while the status is `.notDetermined`. Read it before the request.
- **Android:** the system dialog can show only while the permission is not granted, so request only then. After two denials Android shows nothing and answers `false` at once, so `perm.denied` can include requests that showed no dialog; `shouldShowRequestPermissionRationale` cannot tell them apart reliably.
- **Web:** the prompt shows only while `Notification.permission` is `"default"`. Map the answer: `"granted"` to `perm.granted`, `"denied"` to `perm.denied`, `"default"` (the prompt was dismissed) to `perm.undetermined`.

```swift
func requestNotifications() async {
    let center = UNUserNotificationCenter.current()
    let before = await center.notificationSettings().authorizationStatus
    guard let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge]) else { return }
    if before == .notDetermined {   // the prompt was on screen
        Trackless.feature("notifications_prompt", detail: TracklessDetail.permission(granted ? .granted : .denied))
    }
}
```

```kotlin
import com.tracklesstelemetry.sdk.TracklessDetail.Permission

// In a composable
val askForNotifications = rememberLauncherForActivityResult(
    ActivityResultContracts.RequestPermission()
) { granted ->
    Trackless.feature(
        "notifications_prompt",
        TracklessDetail.permission(if (granted) Permission.GRANTED else Permission.DENIED),
    )
}

// Android 13 (API 33) and later only: earlier versions have no notification prompt.
// Already granted: no prompt, nothing sent.
if (Build.VERSION.SDK_INT >= 33 &&
    context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
    PackageManager.PERMISSION_GRANTED
) {
    askForNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
}
```

```typescript
async function askForNotifications(): Promise<void> {
  if (!("Notification" in window)) return;
  const shown = Notification.permission === "default"; // otherwise no prompt appears
  const answer = await Notification.requestPermission();
  if (shown) {
    const state = answer === "default" ? "undetermined" : answer;
    Trackless.feature("notifications_prompt", TracklessDetail.permission(state));
  }
}
```

### 6.2 `source`: how the app was opened from outside

| Value                 | Shown as     | Swift           | Kotlin         |
| --------------------- | ------------ | --------------- | -------------- |
| `source.widget`       | Widget       | `.widget`       | `WIDGET`       |
| `source.notification` | Notification | `.notification` | `NOTIFICATION` |
| `source.deep_link`    | Link         | `.deepLink`     | `DEEP_LINK`    |
| `source.shortcut`     | Shortcut     | `.shortcut`     | `SHORTCUT`     |
| `source.spotlight`    | Spotlight    | `.spotlight`    | not sent       |
| `source.app_clip`     | App Clip     | `.appClip`      | not sent       |
| `source.other`        | Other        | `.other`        | `OTHER`        |

- **It is a feature, `opened_from`, sent from each handler:** the widget or link URL handler, the notification response, the shortcut and Spotlight continuations. Opening the app through one of them is something the person did.
- It counts every entry through that route, whether the app was already running or not.
- **There is no value for a direct open.** Direct opens are the sessions that sent none. Never send `opened_from` from launch code or the `onSessionStart` hook.
- `source.other` is for a route outside the list (Siri, Handoff, a Live Activity).
- **Never the link itself:** not the URL, its path, a campaign or a referrer. Read the URL in memory to choose the value, and send only the value.
- **The web sends no `opened_from`.** On the web, how a page was reached is attribution, which Trackless does not measure.

**Swift:**

```swift
// The widget's widgetURL (brewtimer://widget/...) and the app's links arrive here.
// The URL is read to choose the value, never sent.
.onOpenURL { url in
    let source: TracklessDetail.Source = url.host == "widget" ? .widget : .deepLink
    Trackless.feature("opened_from", detail: TracklessDetail.source(source))
    router.open(url)
}

// UNUserNotificationCenterDelegate: the person tapped the notification itself
func userNotificationCenter(_ center: UNUserNotificationCenter,
                            didReceive response: UNNotificationResponse) async {
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
    Trackless.feature("opened_from", detail: TracklessDetail.source(.notification))
}
```

**Kotlin:** the app marks each of its own entry points with an `opened_from` extra and reads that marker where the intent arrives; a link arrives as `ACTION_VIEW`. The extra goes on the `Intent` inside each `PendingIntent` the app builds for its widget and notifications, on each dynamic shortcut's `Intent`, and inside each static shortcut's `<intent>` in `res/xml/shortcuts.xml`:

```kotlin
// Widget and notification PendingIntents, and dynamic shortcuts
Intent(context, MainActivity::class.java).putExtra("opened_from", "notification")
```

```xml
<!-- res/xml/shortcuts.xml -->
<intent
    android:action="com.example.ADD_PLANT"
    android:targetClass="com.example.MainActivity"
    android:targetPackage="com.example">
    <extra android:name="opened_from" android:value="shortcut" />
</intent>
```

```kotlin
// In the launcher Activity: onCreate (only when savedInstanceState == null) and onNewIntent
private fun countOpen(intent: Intent) {
    val source = when {
        intent.getStringExtra("opened_from") == "widget" -> TracklessDetail.Source.WIDGET
        intent.getStringExtra("opened_from") == "notification" -> TracklessDetail.Source.NOTIFICATION
        intent.getStringExtra("opened_from") == "shortcut" -> TracklessDetail.Source.SHORTCUT
        intent.action == Intent.ACTION_VIEW -> TracklessDetail.Source.DEEP_LINK
        else -> return   // a direct open sends nothing
    }
    Trackless.feature("opened_from", TracklessDetail.source(source))
}
```

The `savedInstanceState` check matters: a recreated Activity (after rotation, say) receives the same intent again, and must not count it twice.

---

## 7. What not to send

The SDK strips email addresses, phone numbers and SSN-shaped values, and rejects fields that hold a UUID or a long hex ID. Everything else in this list is on you.

| Never send                                                                                                                                                                                                                                             | Why                                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------- |
| IDs of any kind: user, account, order, item, device, IDFA, IDFV, GAID, ANDROID_ID, push tokens, or a hash or shortened form of any ID                                                                                                                  | Identifiers. They can single out a person and spend the budget one value at a time                                                        |
| Anything the app works out from its own record of earlier sessions: first launch, first use, a session count, days since install or since the last open, a streak, new or returning, a count of the person's items so far (plants owned, brews logged) | It links sessions on the device and splits counts by a person's history (new versus returning, cohorts), which Trackless does not measure |
| Free text, search queries, user names, item titles, file names                                                                                                                                                                                         | Personal content, with no fixed set of values                                                                                             |
| URLs with a path or query string, referrers, campaign parameters                                                                                                                                                                                       | Identifying, and on the web it is attribution, which Trackless does not measure                                                           |
| The IP address, or a country or city looked up from it                                                                                                                                                                                                 | Identifying. Region is already automatic, from the device's locale                                                                        |
| Exact numbers that could single someone out                                                                                                                                                                                                            | Use `TracklessDetail.range()`                                                                                                             |
| Attributes of the person in any field: age, gender, income, health, account age, precise location                                                                                                                                                      | Data about the person, not about the app                                                                                                  |
| Every tap, or any event other than a view from a render, appear or mount path that can fire repeatedly (views use that path with guards: §3.1)                                                                                                         | Counts that measure the UI framework, not what people did                                                                                 |
| Screen resolution, viewport size, time zone, battery level, exact brightness or volume, carrier, Wi-Fi network name, device name, installed fonts                                                                                                      | Fingerprinting inputs or identifiers                                                                                                      |
| On mobile: installed-app checks (`canOpenURL`, package queries), OS build strings (`Build.FINGERPRINT`, `Build.DISPLAY`)                                                                                                                               | Fingerprinting inputs                                                                                                                     |
| On the web: the user agent string, the GPU or WebGL renderer, the CPU core count, `navigator.deviceMemory`, `devicePixelRatio`, `navigator.languages`, the connection type                                                                             | Fingerprinting inputs                                                                                                                     |
| Free disk space, the keyboard list, uptime or boot time                                                                                                                                                                                                | Fingerprinting inputs, and APIs Apple requires a declared reason for                                                                      |
| Install date, install source                                                                                                                                                                                                                           | Data about this installation. The SDK reads neither, and the app should not send them                                                     |
| Screen reader state (VoiceOver, TalkBack), Reduce Motion, Bold Text, other accessibility settings                                                                                                                                                      | They can point to a disability                                                                                                            |

---

## 8. The budget check

Each app has a budget of **500 distinct combinations per day, per environment by default** (it can be changed per app), shared by every event type. A combination is a type and name with one of its values:

| Type        | One combination per     |
| ----------- | ----------------------- |
| view        | name and detail         |
| feature     | name and detail         |
| funnel      | funnel name and step    |
| performance | name and threshold      |
| error, info | name and code or detail |

Once the day's budget is spent, combinations first seen after that are dropped for the rest of the day, including a name the app shipped that morning. Combinations already seen keep counting.

- `info()` spends the same single budget every type shares, so session properties and device settings use it like any view, feature or error code.
- An app that sends the whole starter set (15 views, 10 features with up to 6 values each, 2 funnels, 3 timings and 8 error names with their codes) uses at most about 150 combinations.
- Each device setting in §5 other than `device_model` adds 2 to 8. With one or two permissions they come to about 30 to 40 together.
- `device_model` adds about 40 for an iPhone-only app, up to about 130 with iPad, and more with Mac. On Android it adds the short list plus `other`.
- `hourOfDay()` is the usual way past the budget: it writes 24 values per name, so twenty features by hour use 480.
- Record the estimate for each type in the event plan.

---

## 9. The event plan

Write it before any instrumentation code, as `TRACKLESS.md` at the root of the app's repository. If the repository already keeps this kind of document in a `docs/` folder, put it there and tell the developer where.

- It is the developer's file. It never goes to Trackless, and nothing in Trackless reads it.
- It tells every later agent session, including one reading a context pack, what each name means.
- Update it whenever you add, rename or remove a name.

Template:

```markdown
# Trackless event plan

App type: <content / tool / commerce / utility / game / web app / website>
SDK: Trackless <Swift / Android / web> <version: 0.8.0 or later>

## Views

| Name | Detail values | Sent from | Answers |
| ---- | ------------- | --------- | ------- |

## Features

| Name | Detail values | Sent from | Answers |
| ---- | ------------- | --------- | ------- |

## Funnels

| Funnel | Steps, in order | Each step sent from |
| ------ | --------------- | ------------------- |

## Errors

| Name | Codes | Sent from | Answers |
| ---- | ----- | --------- | ------- |

## Info

| Name | Values | Sent from | Answers |
| ---- | ------ | --------- | ------- |

## Performance

| Name | Threshold (s) | Measures from … to … |
| ---- | ------------- | -------------------- |

## Device settings

Chosen: <names>. Not sent: <names, and the developer's reason if they gave one>.

## Opt-ins

measureLaunch: <on / off>. detectHangs: <on / off>. captureUncaught: <on / off>.

## Budget estimate (500 combinations a day, all types)

views <n> · features <n> · funnels <n> · performance <n> · errors and info <n> · total <n>

## Store labels

App Store: <rows>. Google Play: <rows>. Web privacy notice: <items, if any>.
```

---

## 10. Store labels

Every row is declared **Not Linked to User Identity** and **Not Used for Tracking** (App Store), and **collected, not shared** (Google Play).

**App Store privacy label:**

| Row                                 | Declare it when the app sends                                               |
| ----------------------------------- | --------------------------------------------------------------------------- |
| Usage Data → Product Interaction    | any view, feature or funnel step. Every integration                         |
| Diagnostics → Other Diagnostic Data | any `error()` or `info()`, including session properties and device settings |
| Diagnostics → Performance Data      | any `performance()` call, or `measureLaunch` or `detectHangs` on            |
| Diagnostics → Crash Data            | `captureUncaught` on. Not otherwise                                         |

App Tracking Transparency is not required. The SDK ships its own privacy manifest, and none of the device setting reads in §5 is an API Apple requires a declared reason for.

**Google Play Data safety:**

| Row                                    | Declare it when the app sends                                                      |
| -------------------------------------- | ---------------------------------------------------------------------------------- |
| App activity → App interactions        | any view, feature or funnel step. Every integration                                |
| App info and performance → Diagnostics | any `error()`, `info()` or `performance()`, or `measureLaunch` or `detectHangs` on |
| App info and performance → Crash logs  | `captureUncaught` on. Not otherwise                                                |

**Web:** no store label. If the site's privacy notice lists what is measured, add what the plan sends.

An app that sends the whole starter set declares Product Interaction, Other Diagnostic Data and Performance Data on the App Store, and App interactions and Diagnostics on Google Play. The [Privacy Guide](https://tracklesstelemetry.com/privacy-guide/) has the full answers for both forms.

**One more reminder for the developer.** Trackless's privacy pages describe what the SDK collects, and that stays true: the SDK reads no device model and none of the device settings in §5. Once the app sends any setting from §5 itself (an appearance, a permission's state, `session_time`, `device_model`), the app's own privacy policy should no longer say that the app collects nothing about the device's settings, or, with `device_model`, nothing about the device's model.

---

## 11. Worked example: Brew Timer

Brew Timer is a coffee timer on iPhone, iPad, Android and the web. People pick a recipe, set a timer, brew, and rate the result. It has a home-screen timer widget, a "brew finished" notification, a free and a paid tier, and a cloud sync for recipes and a brew journal. App type: **tool**.

Its event plan, compact:

**Views**

| Name             | Detail                                                                             |
| ---------------- | ---------------------------------------------------------------------------------- |
| `onboarding`     | none                                                                               |
| `home`           | none                                                                               |
| `brew_timer`     | none                                                                               |
| `recipe_library` | none                                                                               |
| `recipe_detail`  | the brew method: `pour_over`, `french_press`, `aeropress`, `espresso`, `cold_brew` |
| `brew_history`   | none                                                                               |
| `journal`        | none                                                                               |
| `grind_guide`    | none                                                                               |
| `settings`       | the section: `appearance`, `units`, `notifications`, `account`                     |

**Features**

| Name                                                                 | Detail                                                                | Answers                                                                                       |
| -------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `start_brew`                                                         | the brew method (5 values)                                            | which methods people brew with                                                                |
| `set_timer`                                                          | `TracklessDetail.range(minutes, [0, 1, 2, 4, 6, 10, 30])`             | how long timers are set for                                                                   |
| `brew_finished`                                                      | `TracklessDetail.partOfDay()`                                         | in which part of the day brews finish                                                         |
| `rate_brew`                                                          | none                                                                  | how often a brew is rated                                                                     |
| `save_recipe`                                                        | none                                                                  | how often a recipe is saved                                                                   |
| `share_result`                                                       | none                                                                  | how often a result is shared                                                                  |
| `brew_journal`                                                       | none                                                                  | how often the journal is written in                                                           |
| `recipe_sync`                                                        | `TracklessDetail.outcome(...)`                                        | how recipe syncs end                                                                          |
| `export_history`                                                     | none                                                                  | how often history is exported                                                                 |
| `adjust_grind`, `set_water_temp`, `water_calculator`, `change_units` | none                                                                  | how often each secondary action is used                                                       |
| `timer_sound`                                                        | `chime`, `bell`, `silent`                                             | which sound is chosen                                                                         |
| `change_theme`                                                       | `dark`, `light`, `system`                                             | which theme is chosen in the app's own picker                                                 |
| `enable_notifications`                                               | none                                                                  | how often the onboarding notification button is tapped                                        |
| `opened_from`                                                        | `source.widget` (timer widget), `source.notification` (brew finished) | how often people come in through each                                                         |
| `reminder_scheduled`                                                 | `TracklessDetail.hourOfDay(reminderDate)`                             | the hour people set brew reminders for (iOS and Android, only when notifications are allowed) |

**Funnels**

| Funnel       | Steps                                                                                    |
| ------------ | ---------------------------------------------------------------------------------------- |
| `onboarding` | `welcome`, `pick_method`, `first_recipe`, `start_timer`, `finish_brew` (iOS and Android) |
| `brew_flow`  | `choose_recipe`, `set_params`, `start_timer`, `finish_brew`, `rate_brew`                 |

Brew Timer has a first-run flow of its own on iOS and Android, and its last screen hands the person straight into a first brew. So `onboarding` sends `welcome`, `pick_method` and `first_recipe` from each first-run screen's completion code, then `start_timer` and `finish_brew` when that brew starts and finishes in the same session: a flag in memory, set while the first-run flow is on screen, says the brew was reached from it. Nothing is stored to know that it is the first brew. On the web, first run is a single welcome page, counted by the `onboarding` view: one screen is no funnel, so the web sends no `onboarding` funnel.

**Errors**

| Name                  | Codes                                |
| --------------------- | ------------------------------------ |
| `recipe_sync_failed`  | `http.409`, `http.500`, `http.503`   |
| `journal_sync_failed` | `http.` codes                        |
| `image_upload_failed` | `http.` codes                        |
| `journal_save_failed` | `disk_full`, from the app's own enum |

A recipe sync sends both the `recipe_sync` feature with its `outcome` and, when it fails, `recipe_sync_failed` with its code. That is deliberate, and only because the developer wants both: the outcome gives the share of syncs that succeeded, failed or were cancelled (a person can cancel one), and the error gives the failures by HTTP code, counted in errors per session and the alerts.

**Info**

| Name                       | Values                                           | Sent                                                     |
| -------------------------- | ------------------------------------------------ | -------------------------------------------------------- |
| `tier`                     | `free`, `paid`                                   | `onSessionStart`                                         |
| `units`                    | `metric`, `imperial`                             | `onSessionStart`                                         |
| `session_time`             | `part.*`                                         | `onSessionStart`                                         |
| `appearance`               | `light`, `dark`                                  | `onSessionStart`                                         |
| `text_size`                | `smaller`, `default`, `larger` (iOS and Android) | `onSessionStart`                                         |
| `notifications_permission` | `perm.*`                                         | `onSessionStart`                                         |
| `device_model`             | the GUIDE's recipe (iOS and Android)             | `onSessionStart`                                         |
| `auth_token_expired`       | `token_refresh`                                  | where the token is refreshed without the person noticing |

On the web, Brew Timer sends `session_time`, `appearance` and permission states, nothing else from §5, and no `opened_from`.

`change_theme` and `appearance` are different questions. The first counts choices in the app's own picker. The second counts what the device showed at the start of each session.

**Performance**

| Name            | Threshold | Measures                                     |
| --------------- | --------- | -------------------------------------------- |
| `recipe_load`   | 1 s       | opening a recipe until its steps are shown   |
| `history_query` | 2 s       | opening history until the list is shown      |
| `image_upload`  | 5 s       | sharing a result until the photo is uploaded |

Each timing covers successful runs only. A failed upload sends no `image_upload` time; `image_upload_failed` counts it.

**Opt-ins:** the developer turned on `measureLaunch` (with `launchThresholdSeconds: 2`), `detectHangs` and `captureUncaught`. Brew Timer sends no `app_launch` or `page_load` metric of its own.

`reminder_scheduled` is Brew Timer's one name by hour, within §3.2's limit of one or two: the hour a reminder is set for is the question, and its 24 values are in the budget below. Every other time of day in the plan is a part of the day.

**Budget estimate:** views 16, features about 64 (24 of them `reminder_scheduled`'s hours), funnels 10, performance 5 (with the two opt-in metrics), errors and info about 30 before `device_model`. That is about 124. `device_model` adds up to about 130 for iPhone and iPad together, for a total of at most about 254 of 500.

**Store labels:** App Store: Product Interaction, Other Diagnostic Data, Performance Data, Crash Data. Google Play: App interactions, Diagnostics, Crash logs. Web: if its privacy notice lists what is measured, it adds the page load time, hangs and uncaught errors.
