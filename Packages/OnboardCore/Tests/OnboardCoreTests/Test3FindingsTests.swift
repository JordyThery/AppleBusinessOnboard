import Foundation
import Testing
@testable import OnboardCore
@testable import OnboardUI

// Findings from a 1.4.0-test3 hardware test: a step reported
// as failed although it worked, a card that disagreed with user.json,
// Continue while the Dock waited, and the preflight Retry at login.

private func makeStore() -> StateStore {
    StateStore(rootDirectory: URL(filePath: NSTemporaryDirectory())
        .appending(path: "test3-\(UUID().uuidString)"))
}

/// Probes in which only `existing` files are on the Mac.
private func probes(existing: Set<String> = []) -> OnboardingProbes {
    OnboardingProbes(
        currentUserName: { "alex" },
        fileExists: { existing.contains($0) },
        currentWallpaperPath: { nil },
        currentDefaultApp: { _ in nil }
    )
}

/// Records each action; each one takes `delay`, and can change the system.
private final class SlowActions: OnboardingActing, @unchecked Sendable {
    private let lock = NSLock()
    private var log: [String] = []
    private var results: [String: ItemRecord] = [:]
    private var effects: [String: @Sendable () -> Void] = [:]
    let delay: Duration

    init(delay: Duration = .milliseconds(100)) { self.delay = delay }

    var performed: [String] { lock.withLock { log } }

    func stub(_ id: String, _ record: ItemRecord, then effect: (@Sendable () -> Void)? = nil) {
        lock.withLock {
            results[id] = record
            effects[id] = effect
        }
    }

    func perform(_ item: OnboardingItem, choice: StepChoice?) async -> ItemRecord {
        lock.withLock { log.append(item.id) }
        // Not cancellable on purpose: like the daemon, the work goes on.
        let start = ContinuousClock.now
        while ContinuousClock.now - start < delay {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let (record, effect) = lock.withLock {
            (results[item.id] ?? ItemRecord(outcome: .success, status: .done), effects[item.id])
        }
        effect?()
        return record
    }
}

/// The text in one language.
private func resolve(_ resource: LocalizedStringResource, locale: Locale) -> String {
    var localized = resource
    localized.locale = locale
    return String(localized: localized)
}

@MainActor
private func until(_ condition: () -> Bool) async {
    for _ in 0..<300 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

// MARK: - Issue 1: a cancellation is not a timeout

@Suite struct RootOperationReplyTests {
    /// test3: the step's view task was cancelled when the spinner replaced
    /// the controls, and the time limit ended at once. The reply that came
    /// later must still be used.
    @Test func cancellingTheCallerDoesNotEndTheWait() async {
        let caller = Task { () -> String? in
            await OnboardServiceClient.reply(within: .seconds(5)) { (finish: @escaping @Sendable (String?) -> Void) in
                Task {
                    try? await Task.sleep(for: .milliseconds(150))
                    finish("done")
                }
            }
        }
        try? await Task.sleep(for: .milliseconds(20))
        caller.cancel()
        #expect(await caller.value == "done")
    }

    @Test func noReplyWithinTheLimitIsNil() async {
        let started = ContinuousClock.now
        let value: String? = await OnboardServiceClient.reply(within: .milliseconds(100)) { _ in }
        #expect(value == nil)
        #expect(ContinuousClock.now - started >= .milliseconds(100))
    }

    @Test func aReplyEndsTheWaitBeforeTheLimit() async {
        let started = ContinuousClock.now
        let value: String? = await OnboardServiceClient.reply(within: .seconds(30)) { finish in finish("ok") }
        #expect(value == "ok")
        #expect(ContinuousClock.now - started < .seconds(5))
    }
}

// MARK: - Issue 2: localized text for "no answer"

@Suite struct ServiceNoAnswerTextTests {
    private struct SilentRoot: OnboardingRootServicing {
        func fetchWallpaper(itemID: String, sourceIndex: Int) async throws -> String {
            throw OnboardServiceClient.RootOperationError.noAnswer
        }
    }

    private func context(fileExists: @escaping @Sendable (String) -> Bool = { _ in false }) -> OnboardingActionContext {
        OnboardingActionContext(
            desktopprPath: "/H/desktoppr", dockutilPath: "/H/dockutil", utilutiPath: "/H/utiluti",
            rootService: SilentRoot(),
            fileExists: fileExists,
            openTarget: { _ in true }
        )
    }

    private let wallpaper = OnboardingItem(
        id: "wall",
        kind: .wallpaper(.init(sources: [.remote(URL(string: "https://example.com/wall.jpg")!)]))
    )

    @Test func theCardShowsALocalizedSentenceInsteadOfTheEnglishReason() {
        let step = StepState(
            item: wallpaper,
            status: .suggested,
            record: ItemRecord(outcome: .failed, status: .timedOut, message: OnboardServiceClient.RootOperationError.noAnswer.message)
        )
        let text = OnboardingStrings.failure(for: step)
        #expect(text?.key == OnboardingStrings.serviceDidNotAnswer.key)
        let swedish = resolve(OnboardingStrings.serviceDidNotAnswer, locale: Locale(identifier: "sv"))
        #expect(!swedish.contains("did not answer"))
        #expect(swedish.contains("svarade inte"))
    }

    @Test func otherFailuresKeepTheReasonSentence() {
        let step = StepState(
            item: wallpaper,
            status: .suggested,
            record: ItemRecord(outcome: .failed, status: .downloadFailed, message: "HTTP 404")
        )
        #expect(OnboardingStrings.failure(for: step)?.key == OnboardingStrings.failure(message: "x").key)
    }

    /// A wallpaper download with no answer: the file decides.
    @Test func aWallpaperWhoseFileArrivedDespiteNoAnswerIsApplied() async {
        let url = URL(string: "https://example.com/wall.jpg")!
        let destination = WallpaperLocation.destination(for: .remote(url)).path
        let item = OnboardingItem(id: "wall", kind: .wallpaper(.init(sources: [.remote(url)])))
        let missing = await OnboardingActionRunner(context: context()).perform(item, choice: .wallpaper(sourceIndex: 0))
        #expect(missing.outcome == .failed)
        #expect(missing.status == .timedOut)

        var arrived = context(fileExists: { $0 == destination })
        arrived.runner = ZeroRunner()
        let applied = await OnboardingActionRunner(context: arrived).perform(item, choice: .wallpaper(sourceIndex: 0))
        #expect(applied.outcome == .success)
    }

    private struct ZeroRunner: ProcessRunning {
        func run(executable: String, arguments: [String], environment: [String: String]?,
                 timeout: Duration, lineHandler: (@Sendable (String) -> Void)?) async throws -> ProcessResult {
            ProcessResult(exitCode: 0, standardOutput: "", standardError: "", timedOut: false)
        }
    }
}

// MARK: - Issues 1 and 3: the step's task belongs to the view model

@Suite @MainActor struct ModelOwnedStepTests {
    private func makeModel(items: [OnboardingItem], actions: SlowActions) async -> OnboardingViewModel {
        let engine = OnboardingEngine(items: items, store: makeStore(), probes: probes(), actions: actions)
        let model = OnboardingViewModel(engine: engine)
        model.start(pollInterval: .seconds(3600))
        await until { model.selectedID != nil }
        return model
    }

    /// A step opened while another runs says so and starts afterwards,
    /// exactly once, instead of a silent "request ignored".
    @Test func aMessageOpenedWhileAnotherStepRunsStartsAfterIt() async {
        let actions = SlowActions(delay: .milliseconds(200))
        let model = await makeModel(items: [
            OnboardingItem(id: "dock", kind: .dock(.init(strategies: [.add], items: [])), required: false),
            OnboardingItem(id: "hello", kind: .message, required: true),
        ], actions: actions)

        #expect(model.start(stepID: "dock", choice: .dock(.add)))
        model.select("hello")
        #expect(model.workingStep?.id == "dock", "the message card names the running step")
        await until { actions.performed.count == 2 && !model.isWorking }
        #expect(actions.performed == ["dock", "hello"])
        model.stop()
    }

    /// test5: a finished card doesn't say it waits for the running step
    /// (no Don't Wait there); an unfinished card still does.
    @Test func onlyUnfinishedCardsNameTheRunningStep() async {
        let actions = SlowActions(delay: .milliseconds(300))
        let model = await makeModel(items: [
            OnboardingItem(id: "hello", kind: .message, required: true),
            OnboardingItem(id: "dock", kind: .dock(.init(strategies: [.add], items: [])), required: false),
            OnboardingItem(id: "welcome", kind: .message, required: false),
        ], actions: actions)

        model.select("hello")
        await until { !model.isWorking && model.steps.first { $0.id == "hello" }?.status == .completed }
        #expect(model.start(stepID: "dock", choice: .dock(.add)))
        model.select("hello")
        let step = { (id: String) in model.steps.first { $0.id == id }! }
        #expect(model.stepWaitedOn(by: step("hello")) == nil, "the finished message has nothing to wait for")
        #expect(model.stepWaitedOn(by: step("dock")) == nil, "the running step doesn't wait for itself")
        #expect(model.stepWaitedOn(by: step("welcome"))?.id == "dock")
        await until { !model.isWorking }
        model.stop()
    }
}

// MARK: - Issue 3: one state for the card, the count, user.json and the marker

@Suite struct MeasuredStateWinsTests {
    private let done = "/tmp/abo-test3/signed-in"

    private func engine(items: [OnboardingItem], store: StateStore, existing: Set<String>) -> OnboardingEngine {
        OnboardingEngine(items: items, store: store, probes: probes(existing: existing), actions: SlowActions(delay: .zero))
    }

    private var openStep: OnboardingItem {
        OnboardingItem(
            id: "open",
            kind: .open(target: .url(URL(string: "https://example.com")!), completion: .validatePath),
            required: true,
            validatePath: done
        )
    }

    /// test3: user.json said failed, the card showed a check. The measured
    /// state wins, and the guide can complete.
    @Test func aFailedStepThatIsDoneOnTheMacIsRecordedAsDone() async throws {
        let store = makeStore()
        try store.saveUserState(UserState(items: [
            "open": ItemRecord(outcome: .failed, status: .failed, message: "could not open the target"),
        ]))
        let steps = await engine(items: [openStep], store: store, existing: [done]).refresh()
        #expect(steps[0].status == .completed)
        #expect(steps[0].record?.outcome == .success)
        let saved = try #require(try store.loadUserState())
        #expect(saved.items["open"]?.outcome == .success)
        #expect(saved.completedAt != nil, "the completion marker is written")
    }

    @Test func aFailedStepThatIsNotDoneStaysFailed() async throws {
        let store = makeStore()
        try store.saveUserState(UserState(items: [
            "open": ItemRecord(outcome: .failed, status: .failed, message: "could not open the target"),
        ]))
        let steps = await engine(items: [openStep], store: store, existing: []).refresh()
        #expect(steps[0].status == .suggested)
        #expect(steps[0].record?.outcome == .failed)
    }

    /// A real failure never quietly becomes done: only step types whose
    /// result is measured.
    @Test func onlyReliablyMeasuredStepTypesMayReplaceAFailure() {
        func item(_ kind: OnboardingItem.Kind, validatePath: String? = nil) -> OnboardingItem {
            OnboardingItem(id: "x", kind: kind, validatePath: validatePath)
        }
        let url = URL(string: "https://example.com")!
        #expect(OnboardingDerivation.measuresResultReliably(item(.wallpaper(.init(sources: [.remote(url)])))))
        #expect(OnboardingDerivation.measuresResultReliably(item(.open(target: .url(url), completion: .validatePath), validatePath: "/tmp/x")))
        #expect(!OnboardingDerivation.measuresResultReliably(item(.open(target: .url(url), completion: .manual))))
        #expect(!OnboardingDerivation.measuresResultReliably(item(.dock(.init(strategies: [.add], items: [])))))
        #expect(!OnboardingDerivation.measuresResultReliably(item(.message)))
        #expect(!OnboardingDerivation.measuresResultReliably(item(.defaultApps(.init(browsers: ["com.example.browser"])))))
    }
}

// MARK: - Issue 4: Continue and Don't Wait while the Dock waits

@Suite struct DockStopWaitingTests {
    private final class Ticks: @unchecked Sendable {
        private let lock = NSLock()
        private var value = Date(timeIntervalSince1970: 1_800_000_000)
        private(set) var sleeps = 0
        var now: Date { lock.withLock { value } }
        func tick(_ board: OnboardingWaitBoard, stopAfter: Int) {
            lock.withLock {
                sleeps += 1
                value += 2
                if sleeps == stopAfter { board.requestStopWaiting() }
            }
        }
    }

    private struct ZeroRunner: ProcessRunning {
        func run(executable: String, arguments: [String], environment: [String: String]?,
                 timeout: Duration, lineHandler: (@Sendable (String) -> Void)?) async throws -> ProcessResult {
            ProcessResult(exitCode: 0, standardOutput: "", standardError: "", timedOut: false)
        }
    }

    private struct NoRoot: OnboardingRootServicing {
        func fetchWallpaper(itemID: String, sourceIndex: Int) async throws -> String { "" }
    }

    @Test func dontWaitEndsTheWaitAndSetsUpTheDockWithTheAppsThatAreThere() async {
        let board = OnboardingWaitBoard()
        let ticks = Ticks()
        let context = OnboardingActionContext(
            runner: ZeroRunner(),
            desktopprPath: "/H/desktoppr", dockutilPath: "/H/dockutil", utilutiPath: "/H/utiluti",
            rootService: NoRoot(),
            fileExists: { $0 == "/Applications/Slack.app" },
            openTarget: { _ in true },
            sleep: { _ in ticks.tick(board, stopAfter: 3) },
            waitBoard: board,
            now: { ticks.now }
        )
        let item = OnboardingItem(id: "dock", kind: .dock(.init(
            strategies: [.add],
            items: ["/Applications/Google Chrome.app", "/Applications/Slack.app"],
            waitForItemsTimeout: 300
        )))
        let record = await OnboardingActionRunner(context: context).perform(item, choice: .dock(.add))
        #expect(ticks.sleeps == 3, "stops at the next check, not after 300 s")
        #expect(record.outcome == .success)
        #expect(record.detail["added"] == 1)
        #expect(record.detail["skipped"] == 1)
        #expect(board.wait == nil)
    }

    @Test func anEarlierRequestDoesNotEndTheNextWait() {
        let board = OnboardingWaitBoard()
        board.requestStopWaiting()
        board.beginWaiting()
        #expect(!board.isStopRequested)
    }
}

// MARK: - Issue 5: preflight Retry shows its result, with the reason

@Suite struct PreflightRetryResultTests {
    /// test3: Retry at login failed after 8 ms but showed "Retrying…" for a
    /// minute. A failed Retry is one attempt and ends the round.
    @Test func aFailedRetryLeavesNothingToRetryAutomatically() throws {
        let changes = PreflightOutcomeRecording.changes(
            failed: true, dryRun: false, consoleIsSetupAssistant: false,
            deviceState: DeviceState(), session: SetupAssistantSession(),
            userRequested: true, unreachableURLs: ["https://example.invalid"]
        )
        let state = try #require(changes.deviceState)
        #expect(state.preflightFailures == ProvisioningEngine.maxAutomaticAttempts)
        #expect(state.preflightUnreachableURLs == ["https://example.invalid"])

        let display = ProvisioningDisplay(phase: .preflightFailed, retriesExhausted: true,
                                          unreachableURLs: state.preflightUnreachableURLs)
        #expect(display.isSettled, "the round ends, so the button stops spinning")
        #expect(display.canRetryPreflight, "Retry failed items is offered again")
    }

    @Test func automaticFailuresStillCountOneByOne() throws {
        let changes = PreflightOutcomeRecording.changes(
            failed: true, dryRun: false, consoleIsSetupAssistant: false,
            deviceState: DeviceState(), session: SetupAssistantSession()
        )
        #expect(try #require(changes.deviceState).preflightFailures == 1)
    }

    @Test func aPassClearsTheReason() throws {
        let changes = PreflightOutcomeRecording.changes(
            failed: false, dryRun: false, consoleIsSetupAssistant: false,
            deviceState: DeviceState(preflightFailures: 1, preflightUnreachableURLs: ["https://example.invalid"]),
            session: SetupAssistantSession()
        )
        #expect(try #require(changes.deviceState).preflightUnreachableURLs.isEmpty)
    }

    @Test func theReasonTravelsFromTheDaemonToTheWindow() throws {
        let snapshot = ProgressSnapshot.make(
            engineState: .preflightFailed, itemIDs: [], records: [:],
            unreachableURLs: ["https://login.example.invalid/path"]
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(ProgressSnapshot.self, from: data)
        let display = ProvisioningDisplay.make(configuration: nil, snapshot: decoded)
        #expect(display.unreachableHosts == ["login.example.invalid"])

        let swedish = resolve(ProvisioningStrings.unreachable("login.example.invalid"), locale: Locale(identifier: "sv"))
        #expect(swedish.contains("login.example.invalid"))
        #expect(swedish.contains("nätverksanslutningen"))
    }

    @Test func olderProgressFilesHaveNoReason() throws {
        let json = #"{"engineState":"preflightFailed","items":[],"updatedAt":"2026-12-21T14:43:15Z"}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(ProgressSnapshot.self, from: Data(json.utf8))
        #expect(snapshot.unreachableURLs.isEmpty)
    }

    @Test func theReasonIsShownOnlyForAPreflightFailure() {
        let display = ProvisioningDisplay(phase: .completedWithErrors, unreachableURLs: ["https://example.invalid"])
        #expect(display.unreachableHosts.isEmpty)
    }
}

// MARK: - Small things: windowClosedAt

@Suite struct WindowClosedTimeTests {
    @Test func closingKeepsTheWindowAwayAndClosedRecordsTheActualTime() {
        var session = SetupAssistantSession()
        let shown = Date(timeIntervalSince1970: 1_800_000_000)
        session.recordClosing(at: shown)
        #expect(!session.mayLaunchWindow)
        #expect(session.windowClosedAt == nil, "not closed yet: the result is still on screen")

        session.recordClosed(at: shown.addingTimeInterval(5.3))
        #expect(session.windowClosedAt == shown.addingTimeInterval(5.3))
        #expect(session.windowClosingAt == shown)
    }

    @Test func olderSessionFilesStillKeepTheWindowAway() throws {
        let json = #"{"windowClosedAt":"2026-12-21T14:24:25Z"}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let session = try decoder.decode(SetupAssistantSession.self, from: Data(json.utf8))
        #expect(!session.mayLaunchWindow)
    }
}
