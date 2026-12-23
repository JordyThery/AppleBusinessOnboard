import Foundation
import Testing
@testable import OnboardCLI
@testable import OnboardCore
@testable import OnboardUI

// Findings from a 1.4.0-test4 hardware test: Don't Wait and Continue from
// another card while the Dock waited, and a missing progress.json reported
// as provisioning in progress.

private func makeStore() -> StateStore {
    StateStore(rootDirectory: URL(filePath: NSTemporaryDirectory())
        .appending(path: "test4-\(UUID().uuidString)"))
}

private let probes = OnboardingProbes(
    currentUserName: { "alex" },
    fileExists: { _ in false },
    currentWallpaperPath: { nil },
    currentDefaultApp: { _ in nil }
)

/// Records each action. The Dock reports a wait on the board and waits
/// until it is asked to stop.
private final class Actions: OnboardingActing, @unchecked Sendable {
    private let lock = NSLock()
    private var log: [String] = []
    let board: OnboardingWaitBoard?

    init(board: OnboardingWaitBoard? = nil) {
        self.board = board
    }

    var performed: [String] { lock.withLock { log } }

    func perform(_ item: OnboardingItem, choice: StepChoice?) async -> ItemRecord {
        lock.withLock { log.append(item.id) }
        switch item.kind {
        case .dock:
            if let board {
                board.report(OnboardingWait(missing: ["Google Chrome"], deadline: .now + 300))
                for _ in 0..<500 where !board.isStopRequested {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                board.report(nil)
            }
            return ItemRecord(outcome: .success, status: .done)
        default:
            return ItemRecord(outcome: .success, status: .done)
        }
    }
}

@MainActor
private func until(_ condition: () -> Bool) async {
    for _ in 0..<300 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

private let welcome = OnboardingItem(id: "welcome", kind: .message, required: false)
private let dock = OnboardingItem(id: "dock", kind: .dock(.init(strategies: [.add], items: [])), required: false)

// MARK: - Don't Wait and Continue from another card

@Suite @MainActor struct WaitFromAnotherCardTests {
    private func model(_ items: [OnboardingItem], actions: Actions) async -> OnboardingViewModel {
        let engine = OnboardingEngine(items: items, store: makeStore(), probes: probes, actions: actions)
        let model = OnboardingViewModel(engine: engine, waitBoard: actions.board)
        model.start(pollInterval: .seconds(3600))
        await until { model.selectedID != nil }
        return model
    }

    /// test4 check 6: Don't Wait pressed from another card. That card
    /// stays open and its step starts once the Dock is set up.
    @Test func dontWaitFromAnotherCardStartsThatStepAfterTheDock() async {
        let actions = Actions(board: OnboardingWaitBoard())
        let model = await model([dock, welcome], actions: actions)
        #expect(model.start(stepID: "dock", choice: .dock(.add)))
        await until { model.waiting != nil }
        model.select("welcome")
        #expect(model.waiting != nil, "Don't Wait is offered on this card too")

        model.stopWaiting()
        await until { actions.performed == ["dock", "welcome"] && !model.isWorking }
        #expect(actions.performed == ["dock", "welcome"])
        #expect(model.selectedID == "welcome")
        model.stop()
    }

    /// Continue on another card ends the wait; that card stays open, with
    /// no "required" notice, and starts by itself.
    @Test func continueOnAnotherCardKeepsItOpenAndStartsIt() async {
        let actions = Actions(board: OnboardingWaitBoard())
        // Optional: before, Continue skipped it and opened "welcome".
        let hello = OnboardingItem(id: "hello", kind: .message, required: false)
        let model = await model([dock, hello, welcome], actions: actions)
        #expect(model.start(stepID: "dock", choice: .dock(.add)))
        await until { model.waiting != nil }
        model.select("hello")

        model.advance()
        await until { actions.performed == ["dock", "hello"] && !model.isWorking }
        #expect(actions.performed == ["dock", "hello"])
        #expect(model.selectedID == "hello")
        #expect(model.requiredNoticeStepID == nil)
        model.stop()
    }

    /// Continue on the Dock's own card still moves on once it is set up.
    @Test func continueOnTheDockCardStillMovesOn() async {
        let actions = Actions(board: OnboardingWaitBoard())
        let model = await model([dock, welcome], actions: actions)
        #expect(model.selectedID == "dock")
        #expect(model.start(stepID: "dock", choice: .dock(.add)))
        await until { model.waiting != nil }

        model.advance()
        await until { actions.performed == ["dock", "welcome"] && !model.isWorking }
        #expect(model.selectedID == "welcome")
        model.stop()
    }
}

// MARK: - reset --device and a missing progress.json

@Suite struct NotStartedTests {
    @Test func noProgressFileIsNotStartedAndNotInProgress() {
        #expect(ProvisioningNews(snapshot: nil, dismissedRunAt: nil) == .notStarted)
        #expect(UserSessionGate.shouldPresent(deviceCompleted: false, provisioning: .notStarted))
        #expect(!UserSessionGate.shouldPresent(deviceCompleted: true, provisioning: .notStarted))
    }

    @Test func resetDeviceSaysHowToStartProvisioningNow() {
        #expect(Reset.deviceResetMessage.contains(
            "sudo launchctl kickstart -k system/be.jordythery.applebusinessonboard.daemon"))
    }
}
