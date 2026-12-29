import Foundation
import Testing

@testable import TracklessTelemetry

/// `onSessionStart` (docs/requirements/sdks.md §8.0, "Session start hook"):
/// called once at the start of every session the lifecycle produces, on the
/// main actor, after the session's start is recorded; never twice for one
/// session, never while disabled, and not by a `configure()` with identical
/// settings, which only replaces the closure.
///
/// The lifecycle is driven through the platform-neutral handlers, as in
/// `SessionIdleStateMachineTests`: `handleAppDidEnterBackground` and
/// `handleAppDidBecomeActive` are what UIKit's background and foreground
/// notifications call, and `handleAppDidResignActive`, `handleIdleTimeout` and
/// `handleAppDidBecomeActive` what AppKit's call.
@Suite("Session start hook")
struct SessionStartHookTests {

    private static let keyA = "tl_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    private static let keyB = "tl_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

    private func makeState(
        clock: FakeClock = FakeClock(),
        recorder: TransportRecorder = TransportRecorder()
    ) -> TracklessState {
        TracklessState(
            clock: clock,
            notificationCenter: NotificationCenter(),
            transport: recorder.transport
        )
    }

    private func config(
        apiKey: String = keyA,
        enabled: Bool = true,
        idleTimeout: TimeInterval = 300,
        hook: HookRecorder?
    ) -> TracklessConfig {
        TracklessConfig(
            apiKey: apiKey,
            endpoint: "https://ingest.test",
            environment: .sandbox,
            enabled: enabled,
            onSessionStart: hook?.closure,
            flushIntervalSeconds: 3600,
            suppressWarnings: true,
            sessionIdleTimeoutSeconds: idleTimeout
        )
    }

    // MARK: - When it is called

    @Test("configure() calls it once, on the main thread")
    func calledAtConfigure() async {
        let hook = HookRecorder()
        let state = makeState()

        await state.configure(config(hook: hook))

        #expect(hook.calls == 1)
        #expect(hook.allOnMainThread)

        await state.setEnabled(false)
    }

    @Test("iOS: each return to the foreground calls it once")
    func calledOnEachForegroundReturn() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        for expected in 2...4 {
            clock.advance(10)
            await state.handleAppDidEnterBackground(at: clock.now)
            clock.advance(10)
            await state.handleAppDidBecomeActive(at: clock.now)
            #expect(hook.calls == expected)
        }

        await state.setEnabled(false)
    }

    @Test("A foreground signal while the session is running does not call it again")
    func notCalledTwiceForOneSession() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        // A cold launch can post the foreground notification after configure()
        // already started the session.
        clock.advance(1)
        await state.handleAppDidBecomeActive(at: clock.now)
        clock.advance(1)
        await state.handleAppDidBecomeActive(at: clock.now)

        #expect(hook.calls == 1)

        await state.setEnabled(false)
    }

    @Test("macOS: an activation within the idle window continues the session and does not call it")
    func notCalledWithinIdleWindow() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        clock.advance(100)
        await state.handleAppDidResignActive(at: clock.now)
        clock.advance(100)
        await state.handleAppDidBecomeActive(at: clock.now)

        #expect(hook.calls == 1)
        #expect(await state.isSessionActiveForTesting())

        await state.setEnabled(false)
    }

    @Test("macOS: the first activation after the idle timeout ended the session calls it")
    func calledAfterIdleTimeout() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        clock.advance(100)
        await state.handleAppDidResignActive(at: clock.now)
        clock.advance(301)
        await state.handleIdleTimeout()
        // The timeout ends the session and starts none: nothing to call yet.
        #expect(hook.calls == 1)

        clock.advance(60)
        await state.handleAppDidBecomeActive(at: clock.now)
        #expect(hook.calls == 2)

        await state.setEnabled(false)
    }

    @Test("macOS: an activation past a deadline the timer missed ends, restarts and calls it once")
    func calledWhenActivationPassesDeadline() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        clock.advance(100)
        await state.handleAppDidResignActive(at: clock.now)
        clock.advance(1000)
        await state.handleAppDidBecomeActive(at: clock.now)

        #expect(hook.calls == 2)

        await state.setEnabled(false)
    }

    @Test("A configure() with changed settings calls it for the new session")
    func calledAfterChangedReconfigure() async {
        let hook = HookRecorder()
        let state = makeState()
        await state.configure(config(apiKey: Self.keyA, hook: hook))

        await state.configure(config(apiKey: Self.keyB, hook: hook))

        #expect(hook.calls == 2)

        await state.setEnabled(false)
    }

    @Test("A configure() with identical settings replaces the closure and does not call it")
    func identicalReconfigureReplacesWithoutCalling() async {
        let clock = FakeClock()
        let first = HookRecorder()
        let second = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: first))

        await state.configure(config(hook: second))
        #expect(first.calls == 1)
        #expect(second.calls == 0)

        // The next session calls the replacement only.
        clock.advance(10)
        await state.handleAppDidEnterBackground(at: clock.now)
        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)
        #expect(first.calls == 1)
        #expect(second.calls == 1)

        await state.setEnabled(false)
    }

    @Test("setEnabled(true) calls it for the session it resumes in")
    func calledAfterReenable() async {
        let hook = HookRecorder()
        let state = makeState()
        await state.configure(config(hook: hook))

        await state.setEnabled(false)
        await state.setEnabled(true)
        #expect(hook.calls == 2)

        // Already enabled, with a session running: no new session, no call.
        await state.setEnabled(true)
        #expect(hook.calls == 2)

        await state.setEnabled(false)
    }

    // MARK: - Never while disabled

    @Test("A configuration with enabled: false never calls it, until setEnabled(true)")
    func notCalledWhileConfiguredDisabled() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)

        await state.configure(config(enabled: false, hook: hook))
        clock.advance(10)
        await state.handleAppDidEnterBackground(at: clock.now)
        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)
        #expect(hook.calls == 0)

        await state.setEnabled(true)
        #expect(hook.calls == 1)

        await state.setEnabled(false)
    }

    @Test("After setEnabled(false), no lifecycle signal calls it")
    func notCalledAfterDisable() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        await state.setEnabled(false)
        clock.advance(10)
        await state.handleAppDidEnterBackground(at: clock.now)
        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)

        #expect(hook.calls == 1)
    }

    @Test("After destroy(), no lifecycle signal calls it")
    func notCalledAfterDestroy() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        await state.configure(config(hook: hook))

        await state.destroy()
        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)
        await state.setEnabled(true)

        #expect(hook.calls == 1)
    }

    @Test("No closure: sessions start as before")
    func noClosure() async {
        let state = makeState()
        await state.configure(config(hook: nil))
        let events = await state.drainBufferForTesting()
        #expect(events.contains { $0.type == .session && $0.name == "start" })
        await state.setEnabled(false)
    }

    // MARK: - Sessions started from inside it

    @Test("A configure() with changed settings from inside the hook starts a session without calling it again")
    func reconfigureInsideHookDoesNotRecurse() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let state = makeState(clock: clock)
        // Alternates the key on every call: without the guard, each call
        // would start a session that calls the hook again, forever.
        let keys = KeyAlternator(Self.keyA, Self.keyB)
        let configA = config(apiKey: Self.keyA, hook: hook)
        let configB = config(apiKey: Self.keyB, hook: hook)
        hook.onCall = {
            let next = keys.next() == Self.keyA ? configA : configB
            return [Task { await state.configure(next) }]
        }
        await state.configure(config(apiKey: Self.keyA, hook: hook))
        await hook.settle()
        await hook.settle()

        #expect(hook.calls == 1)
        #expect(await state.isSessionActiveForTesting())

        // The replaced closure runs at the next session, once.
        hook.onCall = nil
        clock.advance(10)
        await state.handleAppDidEnterBackground(at: clock.now)
        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)
        #expect(hook.calls == 2)

        await state.setEnabled(false)
    }

    @Test("setEnabled(false) then setEnabled(true) from inside the hook does not call it again")
    func reenableInsideHookDoesNotRecurse() async {
        let hook = HookRecorder()
        let state = makeState()
        hook.onCall = {
            [Task {
                await state.setEnabled(false)
                await state.setEnabled(true)
            }]
        }
        await state.configure(config(hook: hook))
        await hook.settle()
        await hook.settle()

        #expect(hook.calls == 1)
        #expect(await state.isSessionActiveForTesting())

        await state.setEnabled(false)
    }

    @Test("Outside the hook, the scope is not bound")
    func scopeIsUnboundOutsideTheHook() {
        #expect(SessionStartHookScope.isRunning == false)
    }

    // MARK: - Events sent inside it

    @Test("Events sent inside it count in the new session: depth and reach")
    func eventsLandInTheNewSession() async {
        let clock = FakeClock()
        let hook = HookRecorder()
        let recorder = TransportRecorder()
        let state = makeState(clock: clock, recorder: recorder)
        hook.onCall = {
            [
                Task { await state.recordError(name: "plan", severity: .info, code: "paid") },
                Task { await state.recordEvent(type: .feature, name: "hook_feature") },
            ]
        }
        await state.configure(config(hook: hook))
        await hook.settle()

        let first = await state.drainBufferForTesting()
        #expect(first.contains { $0.type == .session && $0.name == "start" })
        #expect(first.contains { $0.type == .feature && $0.name == "hook_feature" && $0.firstUses == 1 })
        #expect(first.contains {
            $0.type == .error && $0.name == "plan" && $0.severity == .info && $0.code == "paid"
                && $0.firstOccurrences == 1
        })

        // The next session: the hook's events are marked again, and the
        // session that ends counts both in its depth. Backgrounding flushes the
        // end at once, so it is read from what was sent.
        clock.advance(10)
        await state.handleAppDidEnterBackground(at: clock.now)
        let end = recorder.events(apiKey: Self.keyA).first { $0.type == .session && $0.name == "end" }
        #expect(end?.stepIndex == 2)

        clock.advance(10)
        await state.handleAppDidBecomeActive(at: clock.now)
        await hook.settle()
        let second = await state.drainBufferForTesting()
        #expect(second.contains { $0.type == .session && $0.name == "start" })
        #expect(second.contains { $0.type == .feature && $0.name == "hook_feature" && $0.firstUses == 1 })
        #expect(second.contains { $0.type == .error && $0.name == "plan" && $0.firstOccurrences == 1 })

        await state.endSessionForTesting()
        let secondEnd = await state.drainBufferForTesting().first { $0.type == .session && $0.name == "end" }
        #expect(secondEnd?.stepIndex == 2)

        await state.setEnabled(false)
    }

    // MARK: - The gate

    @Test("The gate admits only the generation that is open")
    func gate() {
        let gate = SessionStartGate()
        let first = gate.open()
        #expect(gate.isCurrent(first))
        let second = gate.open()
        #expect(!gate.isCurrent(first))
        #expect(gate.isCurrent(second))
        gate.close()
        #expect(!gate.isCurrent(second))
    }
}

// MARK: - Test Helpers

/// Hands out two keys in turn.
final class KeyAlternator: @unchecked Sendable {
    private let lock = NSLock()
    private let keys: [String]
    private var index = 0

    init(_ first: String, _ second: String) {
        keys = [second, first]
    }

    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        let key = keys[index % 2]
        index += 1
        return key
    }
}

/// Counts the hook's calls and where they ran, and holds the tasks the hook's
/// events were sent on, so a test can await them.
final class HookRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    private var _allOnMainThread = true
    private var _tasks: [Task<Void, Never>] = []

    /// Sends the hook's events: returns the tasks they were sent on.
    var onCall: (@Sendable () -> [Task<Void, Never>])?

    var calls: Int {
        lock.lock()
        defer { lock.unlock() }
        return _calls
    }

    var allOnMainThread: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _allOnMainThread
    }

    var closure: @MainActor @Sendable () -> Void {
        { [self] in record(onMain: Thread.isMainThread) }
    }

    private func record(onMain: Bool) {
        let tasks = onCall?() ?? []
        lock.lock()
        _calls += 1
        _allOnMainThread = _allOnMainThread && onMain
        _tasks += tasks
        lock.unlock()
    }

    /// Wait for every event the hook has sent so far to reach the state.
    func settle() async {
        for task in takeTasks() { await task.value }
    }

    private func takeTasks() -> [Task<Void, Never>] {
        lock.lock()
        defer { lock.unlock() }
        let tasks = _tasks
        _tasks = []
        return tasks
    }
}
