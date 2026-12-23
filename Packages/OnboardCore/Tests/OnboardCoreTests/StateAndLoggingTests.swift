import CoreGraphics
import Foundation
import Testing
@testable import OnboardCore

@Suite struct StateStoreTests {
    private func makeStore() throws -> StateStore {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "onboard-tests-\(UUID().uuidString)")
        return StateStore(rootDirectory: directory)
    }

    @Test func deviceStateRoundTrip() throws {
        let store = try makeStore()
        defer { try? store.reset() }

        #expect(try store.loadDeviceState() == nil)

        var state = DeviceState()
        state.items["slack"] = ItemRecord(outcome: .success, status: .installed)
        state.lastRunAt = Date(timeIntervalSince1970: 1_760_000_000)
        try store.saveDeviceState(state)

        let loaded = try #require(try store.loadDeviceState())
        #expect(loaded.items["slack"]?.outcome == .success)
        #expect(loaded.completedAt == nil)
    }

    @Test func userStateRoundTripAndReset() throws {
        let store = try makeStore()
        defer { try? store.reset() }

        var state = UserState()
        state.appliedWallpaperSHA256 = String(repeating: "ab", count: 32)
        try store.saveUserState(state)

        let loaded = try #require(try store.loadUserState())
        #expect(loaded.appliedWallpaperSHA256?.count == 64)

        try store.reset()
        #expect(try store.loadUserState() == nil)
    }

    /// An undecodable file is moved aside and the load throws, rather than
    /// being read as absent (which would discard the completion marker).
    @Test func corruptStateIsQuarantinedNotBlanked() throws {
        let store = try makeStore()
        defer { try? store.reset() }

        try FileManager.default.createDirectory(
            at: store.deviceStateURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{not json".utf8).write(to: store.deviceStateURL)

        #expect(throws: (any Error).self) { try store.loadDeviceState() }

        let quarantined = store.deviceStateURL
            .deletingLastPathComponent()
            .appending(path: "device.json.corrupt")
        #expect(FileManager.default.fileExists(atPath: quarantined.path))
        #expect(!FileManager.default.fileExists(atPath: store.deviceStateURL.path))
        // The next load finds no state.
        #expect(try store.loadDeviceState() == nil)
    }

    /// A damaged device.json makes the state unknown, also at every later
    /// daemon start, so a finished Mac is not provisioned again and an
    /// unfinished one is not classified as existing.
    @Test func damagedDeviceStateStaysUnreadableUntilReset() throws {
        let store = try makeStore()
        defer { try? store.reset() }
        #expect(store.checkDeviceState() == .absent)

        try FileManager.default.createDirectory(at: store.stateDirectory, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: store.deviceStateURL)
        #expect(store.checkDeviceState() == .unreadable)
        #expect(store.checkDeviceState() == .unreadable, "the next start still knows")

        try store.resetDevice()
        guard case .readable(let state) = store.checkDeviceState() else {
            Issue.record("reset --device leaves a readable state")
            return
        }
        #expect(state.completedAt == nil)
    }

    /// reset --device removes the state and progress, but keeps the
    /// downloaded wallpapers that users' desktops point to.
    @Test func deviceResetKeepsDownloadedWallpapers() throws {
        let store = try makeStore()
        defer { try? store.reset() }
        try store.saveDeviceState(DeviceState(completedAt: .now))
        try store.saveSetupAssistantSession(SetupAssistantSession(windowClosedAt: .now))
        try Data("{}".utf8).write(to: store.progressFileURL)
        let wallpaperFolder = store.rootDirectory.appending(path: "wallpaper")
        try FileManager.default.createDirectory(at: wallpaperFolder, withIntermediateDirectories: true)
        let wallpaper = wallpaperFolder.appending(path: "0123abcd-desktop.jpg")
        try Data("image".utf8).write(to: wallpaper)

        try store.resetDevice()

        #expect(FileManager.default.fileExists(atPath: wallpaper.path))
        #expect(!FileManager.default.fileExists(atPath: store.progressFileURL.path))
        #expect(try store.loadSetupAssistantSession() == nil)
        let state = try #require(try store.loadDeviceState())
        #expect(state.completedAt == nil)
        #expect(state.resetAt != nil)
    }

    /// A file restored by hand is used, even with the damaged copy beside it.
    @Test func restoredDeviceStateIsReadAgain() throws {
        let store = try makeStore()
        defer { try? store.reset() }
        try FileManager.default.createDirectory(at: store.stateDirectory, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: store.corruptDeviceStateURL)
        #expect(store.checkDeviceState() == .unreadable)
        try store.saveDeviceState(DeviceState(completedAt: .now))
        guard case .readable(let state) = store.checkDeviceState() else {
            Issue.record("expected the restored state")
            return
        }
        #expect(state.completedAt != nil)
    }
}

@Suite struct RotatingFileSinkTests {
    @Test func rotatesAtLimitAndPrunes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "onboard-log-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let logURL = directory.appending(path: "onboard.log")

        // 0 MB limit: every write rotates; keep 2 archives.
        let sink = RotatingFileSink(fileURL: logURL, maxFileSizeMB: 0, keepArchives: 2)
        for index in 0..<5 {
            sink.write("line \(index)")
        }

        let contents = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(contents.contains("onboard.log.1"))
        #expect(contents.contains("onboard.log.2"))
        #expect(!contents.contains("onboard.log.3"), "keepArchives=2 must prune older archives, got \(contents)")

        let newest = try String(contentsOf: directory.appending(path: "onboard.log.1"), encoding: .utf8)
        #expect(newest.contains("line 4"))
    }
}

@Suite struct PeerRequirementTests {
    /// Errors in the requirement string only appear in signed builds.
    @Test func namesBothSigningIdentitiesExactly() {
        let requirement = CodeSigning.peerRequirement(teamIdentifier: "TEAMID1234")
        #expect(requirement.contains("identifier \"be.jordythery.applebusinessonboard\""))
        #expect(requirement.contains("identifier \"be.jordythery.applebusinessonboard.daemon\""))
        #expect(requirement.contains("certificate leaf[subject.OU] = \"TEAMID1234\""))
        #expect(requirement.contains("anchor apple generic"))
    }

    /// `identifier` matches exactly; a trailing `*` would reject every peer.
    @Test func usesNoWildcard() {
        #expect(!CodeSigning.peerRequirement(teamIdentifier: "TEAMID1234").contains("*"))
    }

    @Test func daemonIdentifierIsUnderTheAppIdentifier() {
        // Matches build-pkg.sh's `codesign --identifier`.
        #expect(ServiceIdentity.daemonSigningIdentifier == ServiceIdentity.bundleIdentifier + ".daemon")
    }
}

@Suite struct RelaunchPolicyTests {
    @Test func relaunchesUpToTheLimitThenStops() {
        var policy = RelaunchPolicy(limit: 3)
        for _ in 0..<3 {
            #expect(policy.canRelaunch)
            policy.recordRelaunch()
        }
        #expect(!policy.canRelaunch)
        #expect(policy.isExhausted)
        #expect(policy.relaunchCount == 3)
    }

    /// Suppression takes effect immediately.
    @Test func suppressionWinsAtOnce() {
        var policy = RelaunchPolicy()
        #expect(policy.canRelaunch)
        policy.suppress()
        #expect(!policy.canRelaunch)
        #expect(policy.isSuppressed)
        // Suppressed is not the same as exhausted.
        #expect(!policy.isExhausted)
    }

    @Test func suppressionIsIdempotentAndFinal() {
        var policy = RelaunchPolicy()
        policy.suppress()
        policy.suppress()
        policy.recordRelaunch()
        #expect(!policy.canRelaunch)
    }

    /// A limit of 0 never relaunches.
    @Test func zeroLimitNeverRelaunches() {
        let policy = RelaunchPolicy(limit: 0)
        #expect(!policy.canRelaunch)
        #expect(policy.isExhausted)
    }
}

@Suite struct EscapeHatchTests {
    @Test func firesOnControlOptionCommandQ() {
        #expect(EscapeHatch.matches(modifiers: [.control, .option, .command], characters: "q"))
        #expect(EscapeHatch.matches(modifiers: [.control, .option, .command], characters: "Q"))
        // Shift allowed.
        #expect(EscapeHatch.matches(modifiers: [.control, .option, .command, .shift], characters: "q"))
    }

    @Test func doesNotFireOnNearMisses() {
        #expect(!EscapeHatch.matches(modifiers: [.command], characters: "q"))
        #expect(!EscapeHatch.matches(modifiers: [.control, .command], characters: "q"))
        #expect(!EscapeHatch.matches(modifiers: [.option, .command], characters: "q"))
        #expect(!EscapeHatch.matches(modifiers: [.control, .option], characters: "q"))
        #expect(!EscapeHatch.matches(modifiers: [], characters: "q"))
        #expect(!EscapeHatch.matches(modifiers: [.control, .option, .command], characters: "w"))
        #expect(!EscapeHatch.matches(modifiers: [.control, .option, .command], characters: nil))
        #expect(!EscapeHatch.matches(modifiers: [.control, .option, .command], characters: ""))
    }

    /// fn is not allowed.
    @Test func functionKeyBlocksIt() {
        #expect(!EscapeHatch.matches(
            modifiers: [.control, .option, .command, .function],
            characters: "q"
        ))
    }
}

@Suite struct SnapshotFromRecordsTests {
    private let records: [String: ItemRecord] = [
        "slack": ItemRecord(outcome: .success, status: .installed),
        "edge": ItemRecord(outcome: .success, status: .installed),
        "1password": ItemRecord(outcome: .skipped, status: .notNeeded),
        "teamviewerqs": ItemRecord(outcome: .failed, status: .downloadFailed),
    ]
    private let ids = ["slack", "edge", "1password", "teamviewerqs"]

    /// A completed run keeps its item records when republished.
    @Test func completedRunReportsWhatWasPersisted() {
        let snapshot = ProgressSnapshot.make(
            engineState: .completed,
            itemIDs: ids,
            records: records
        )
        #expect(snapshot.items.map(\.outcome) == [.success, .success, .skipped, .failed])
        #expect(snapshot.completedCount == 3)
        #expect(snapshot.failedCount == 1)
        #expect(snapshot.items.map(\.id) == ids, "configuration order is preserved")
    }

    @Test func unknownItemsFallBackToPending() {
        let snapshot = ProgressSnapshot.make(
            engineState: .running,
            itemIDs: ids + ["brand-new"],
            records: records
        )
        #expect(snapshot.items.last?.outcome == .pending)
        #expect(snapshot.items.last?.status == .waiting)
    }

    @Test func noRecordsYetIsAllPending() {
        let snapshot = ProgressSnapshot.make(engineState: .waitingForConfig, itemIDs: ids, records: [:])
        #expect(snapshot.completedCount == 0)
        #expect(snapshot.items.allSatisfy { $0.outcome == .pending })
    }

    @Test func statusTextsAndDetailRideAlong() {
        let snapshot = ProgressSnapshot.make(
            engineState: .running,
            itemIDs: ["dock"],
            records: ["dock": ItemRecord(outcome: .running, status: .running, detail: ["added": 7])],
            statusTexts: ["dock": "Adding Privileges"]
        )
        #expect(snapshot.items[0].detail["added"] == 7)
        #expect(snapshot.items[0].statusText == "Adding Privileges")
    }
}

@Suite struct UserStateDecodingTests {
    /// Older user.json files without `dismissedProvisioningRunAt` still decode.
    @Test func aStateFileWithoutTheDismissalFieldStillDecodes() throws {
        let json = """
        {"schemaVersion":1,"items":{},"completedAt":"2026-09-19T06:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let state = try decoder.decode(UserState.self, from: Data(json.utf8))
        #expect(state.completedAt != nil)
        #expect(state.dismissedProvisioningRunAt == nil)
    }

    /// The dismissal is saved.
    @Test func theDismissalSurvivesASaveAndLoad() throws {
        let store = StateStore(rootDirectory: FileManager.default.temporaryDirectory
            .appending(path: "user-state-tests-\(UUID().uuidString)"))
        defer { try? store.reset() }

        let when = Date(timeIntervalSince1970: 1_790_000_000)
        try store.saveUserState(UserState(dismissedProvisioningRunAt: when))
        let loaded = try #require(try store.loadUserState())
        #expect(loaded.dismissedProvisioningRunAt == when)
    }
}

@Suite struct DeviceStateDecodingTests {
    /// Older device.json files without `preflightFailures` still decode.
    @Test func aStateFileWithoutThePreflightCountStillDecodes() throws {
        let json = """
        {"schemaVersion":1,"items":{},"completedAt":"2026-09-19T06:00:00Z","lastRunAt":"2026-09-19T05:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let state = try decoder.decode(DeviceState.self, from: Data(json.utf8))
        #expect(state.completedAt != nil)
        #expect(state.preflightFailures == 0)
    }

    @Test func thePreflightCountSurvivesASaveAndLoad() throws {
        let store = StateStore(rootDirectory: FileManager.default.temporaryDirectory
            .appending(path: "device-state-tests-\(UUID().uuidString)"))
        defer { try? store.reset() }

        try store.saveDeviceState(DeviceState(preflightFailures: 2))
        #expect(try store.loadDeviceState()?.preflightFailures == 2)
    }
}

@Suite struct UserSessionGateTests {
    private func snapshot(
        _ state: ProgressSnapshot.EngineState,
        startedAt: Date? = Date(timeIntervalSince1970: 1_000)
    ) -> ProgressSnapshot {
        ProgressSnapshot(engineState: state, items: [], startedAt: startedAt)
    }

    /// A completed Mac with no onboarding work shows nothing.
    @Test func finishedDeviceSaysNothing() {
        #expect(!UserSessionGate.shouldPresent(deviceCompleted: true, provisioning: .nothing))
    }

    /// A run in progress is shown.
    @Test func unfinishedRunPresents() {
        #expect(UserSessionGate.shouldPresent(deviceCompleted: false, provisioning: .inProgress))
    }

    /// A failed run is shown.
    @Test func failedRunStillPresents() {
        #expect(UserSessionGate.shouldPresent(deviceCompleted: false, provisioning: .unseenFailure))
    }

    /// A failure already dismissed is not shown again.
    @Test func aDismissedFailureWithNoWorkLeftSaysNothing() {
        #expect(!UserSessionGate.shouldPresent(
            deviceCompleted: false,
            hasOutstandingUserWork: false,
            provisioning: .nothing
        ))
    }

    /// An ineligible Mac shows nothing, even with onboarding configured.
    @Test func anIneligibleMacShowsNothingEvenWithOnboardingOutstanding() {
        #expect(!UserSessionGate.shouldPresent(
            deviceCompleted: false,
            hasOutstandingUserWork: true,
            provisioning: .ineligible
        ))
        #expect(!UserSessionGate.shouldPresent(
            deviceCompleted: false,
            hasOutstandingUserWork: false,
            provisioning: .ineligible
        ))
    }

    /// Ineligibility is a snapshot flag, separate from `preflightFailed`.
    @Test func ineligibilityOutranksADismissalAndIsNotJustPreflightFailed() {
        let ran = Date(timeIntervalSince1970: 1_000)
        let refused = ProgressSnapshot(
            engineState: .preflightFailed, items: [], startedAt: ran, ineligible: true
        )
        // Dismissal does not change ineligibility.
        #expect(ProvisioningNews(snapshot: refused, dismissedRunAt: ran) == .ineligible)

        let networkFailure = ProgressSnapshot(
            engineState: .preflightFailed, items: [], startedAt: ran, ineligible: false
        )
        #expect(ProvisioningNews(snapshot: networkFailure, dismissedRunAt: ran) == .nothing)
        #expect(ProvisioningNews(snapshot: networkFailure, dismissedRunAt: nil) == .unseenFailure)
    }

    /// Outstanding onboarding is always shown.
    @Test func outstandingUserWorkWins() {
        #expect(UserSessionGate.shouldPresent(
            deviceCompleted: true,
            hasOutstandingUserWork: true,
            provisioning: .nothing
        ))
    }

    // MARK: - Reading the news

    @Test func aRunStillGoingIsInProgress() {
        for state in [ProgressSnapshot.EngineState.waitingForConfig, .preflight, .running] {
            #expect(ProvisioningNews(snapshot: snapshot(state), dismissedRunAt: nil) == .inProgress)
        }
    }

    /// No snapshot yet is "not started", not progress (test4).
    @Test func nothingPublishedYetIsNotStarted() {
        #expect(ProvisioningNews(snapshot: nil, dismissedRunAt: nil) == .notStarted)
    }

    @Test func aCleanRunSaysNothing() {
        #expect(ProvisioningNews(snapshot: snapshot(.completed), dismissedRunAt: nil) == .nothing)
    }

    /// Dismissal applies to one run; a newer failure is shown.
    @Test func aFailureIsNewsUntilThisRunHasBeenDismissed() {
        let ran = Date(timeIntervalSince1970: 1_000)
        let failed = snapshot(.completedWithErrors, startedAt: ran)

        #expect(ProvisioningNews(snapshot: failed, dismissedRunAt: nil) == .unseenFailure)
        #expect(ProvisioningNews(snapshot: failed, dismissedRunAt: ran) == .nothing)
        #expect(ProvisioningNews(snapshot: failed, dismissedRunAt: ran.addingTimeInterval(-60)) == .unseenFailure)
    }

    /// A preflight failure counts as a failure.
    @Test func aPreflightFailureIsAlsoNews() {
        #expect(ProvisioningNews(snapshot: snapshot(.preflightFailed), dismissedRunAt: nil) == .unseenFailure)
    }
}

@Suite struct DeviceInfoTests {
    /// Missing fields are omitted, not shown as "(null)".
    @Test func formatsWhatItHasAndOmitsWhatItDoesnt() {
        let full = DeviceInfo(
            marketingName: "MacBook Pro (14-inch, Nov 2023)",
            computerName: "Contoso - MacBook Pro 14 - C02ABC123DEF",
            modelIdentifier: "Mac15,6",
            chip: "Apple M3 Pro",
            memoryBytes: 18 * 1024 * 1024 * 1024,
            storageBytes: 494_384_795_648,
            serialNumber: "C02ABC123DEF",
            osVersion: "macOS 27.0 (26A428)",
            isOnline: true
        )
        #expect(full.memory?.contains("18") == true)
        #expect(full.storage?.contains("494") == true)
        #expect(full.marketingName == "MacBook Pro (14-inch, Nov 2023)")

        let sparse = DeviceInfo(
            computerName: "Mac",
            modelIdentifier: "Mac15,6",
            serialNumber: nil,
            osVersion: "macOS 27.0"
        )
        #expect(sparse.memory == nil)
        #expect(sparse.storage == nil)
        #expect(sparse.marketingName == nil)
        #expect(sparse.isOnline == nil)
    }

    /// The serial is omitted when the computer name contains it.
    @Test func summaryDropsADuplicateSerial() {
        let named = DeviceInfo(
            computerName: "Contoso — MacBook Pro 14 — C02ABC123DEF",
            modelIdentifier: "Mac15,6",
            serialNumber: "C02ABC123DEF",
            osVersion: "macOS 27.0"
        )
        #expect(named.summary == "Contoso — MacBook Pro 14 — C02ABC123DEF · Mac15,6 · macOS 27.0")

        let plain = DeviceInfo(
            computerName: "MacBook Air",
            modelIdentifier: "Mac15,13",
            serialNumber: "C02ABC123DEF",
            osVersion: "macOS 27.0"
        )
        #expect(plain.summary.contains("C02ABC123DEF"))
    }

    /// Reads the real device.
    @Test func currentDeviceResolvesTheEssentials() {
        let device = DeviceInfo.current()
        #expect(!device.computerName.isEmpty)
        #expect(device.modelIdentifier != "Mac", "hw.model should resolve")
        #expect(device.chip != nil, "machdep.cpu.brand_string should resolve")
        #expect(device.memoryBytes != nil)
        #expect(device.storageBytes != nil)
        #expect(device.osVersion.hasPrefix("macOS "))
        #expect(device.marketingName != nil, "IODeviceTree:/product product-name should resolve")
    }
}

/// Simulates `/usr/bin/log` being unavailable.
private struct FailingRunner: ProcessRunning {
    struct Unavailable: Error, LocalizedError {
        var errorDescription: String? { "no such executable" }
    }

    func run(
        executable: String,
        arguments: [String],
        environment: [String: String]?,
        timeout: Duration,
        lineHandler: (@Sendable (String) -> Void)?
    ) async throws -> ProcessResult {
        throw Unavailable()
    }
}

@Suite struct LogInspectionTests {
    private func temporaryFile(_ contents: String) throws -> URL {
        let url = URL(filePath: NSTemporaryDirectory())
            .appending(path: "logtest-\(UUID().uuidString).log")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Only the end of a large file is read.
    @Test func tailReadsTheEndAndDropsAPartialLine() throws {
        let lines = (1...4000).map { "line \($0) padded out to make this file large enough to trim" }
        let url = try temporaryFile(lines.joined(separator: "\n"))
        defer { try? FileManager.default.removeItem(at: url) }

        let tail = LogInspection.tail(url, maxBytes: 2_000)
        #expect(tail.count <= 2_000)
        #expect(tail.contains("line 4000"))
        #expect(!tail.contains("line 1 padded"), "should have read only the end")
        // The first line is complete.
        let first = tail.split(separator: "\n").first ?? ""
        #expect(first.hasPrefix("line "), "got a partial line: \(first)")
    }

    @Test func tailOfAMissingFileIsEmptyNotACrash() {
        #expect(LogInspection.tail(URL(filePath: "/var/log/definitely-not-here.log")).isEmpty)
    }

    @Test func summarizeKeepsOnlyMatchingLines() {
        let text = """
        2026-03-04 INFO  : chatty detail nobody needs
        2026-03-04 REQ   : Downloading Slack
        2026-03-04 INFO  : more chatter
        2026-03-04 REQ   : Installed Slack
        """
        let summary = LogInspection.summarize(text, patterns: ["REQ"])
        #expect(summary.split(separator: "\n").count == 2)
        #expect(summary.contains("Downloading"))
        #expect(!summary.contains("chatter"))
    }

    /// No patterns returns the whole text.
    @Test func noPatternsMeansNoFiltering() {
        let text = "one\ntwo\nthree"
        #expect(LogInspection.summarize(text, patterns: []) == text)
    }

    @Test func exportCopiesReadableLogsIntoATimestampedFolder() throws {
        let source = try temporaryFile("hello from the onboarding log")
        defer { try? FileManager.default.removeItem(at: source) }

        let parent = URL(filePath: NSTemporaryDirectory())
            .appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }

        let file = LogFile(id: "t", title: "T", source: .file(source))
        let folder = try LogInspection.export([file], to: parent)

        #expect(folder.lastPathComponent.hasPrefix("AppleBusinessOnboardLogs-"))
        let copied = folder.appending(path: source.lastPathComponent)
        #expect(try String(contentsOf: copied, encoding: .utf8) == "hello from the onboarding log")
    }

    /// The folder name is yyyyMMdd-HHmmss with no colon, which Finder shows
    /// as a slash and some file systems and archive tools reject.
    @Test func exportFolderNameHasNoColon() throws {
        let parent = URL(filePath: NSTemporaryDirectory())
            .appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }

        var components = DateComponents()
        components.calendar = .current
        components.timeZone = .current
        components.year = 2026
        components.month = 12
        components.day = 21
        components.hour = 0
        components.minute = 36
        components.second = 41
        let now = try #require(components.date)

        let folder = try LogInspection.export([], to: parent, now: now)
        #expect(!folder.lastPathComponent.contains(":"))
        #expect(folder.lastPathComponent == "AppleBusinessOnboardLogs-20261221-003641")
    }

    /// Export copies a file shared by several tabs once.
    @Test func exportDeduplicatesSharedPaths() throws {
        let source = try temporaryFile("shared")
        defer { try? FileManager.default.removeItem(at: source) }
        let parent = URL(filePath: NSTemporaryDirectory())
            .appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }

        let folder = try LogInspection.export(
            [
                LogFile(id: "a", title: "A", source: .file(source)),
                LogFile(id: "b", title: "B", source: .file(source)),
            ],
            to: parent
        )
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files.count == 1)
    }

    @Test func fourTabsWithDistinctIDs() {
        // Covers both stages.
        #expect(LogFile.all.map(\.title) == ["Apple Business Onboard", "Installomator", "Installer", "MDM"])
        #expect(Set(LogFile.all.map(\.id)).count == LogFile.all.count)
        #expect(LogFile.app.summaryPatterns.isEmpty, "our own log is already terse")
        // Installomator's own log file.
        #expect(LogFile.installomator.source == .file(URL(filePath: "/var/log/Installomator.log")))
    }

    // MARK: - Noise

    /// Hides vendor installers' benign "Package Authoring Error" lines.
    @Test func installerNoiseIsDroppedEvenThoughItSaysError() {
        let text = """
        2026-03-04 11:52:16+02:00 Mac installd[3141]: IFJS: Package Authoring Error: access to path "/Library/Managed Preferences/com.example.vendor.plist" requires <options allow-external-scripts='true'>
        2026-03-04 11:52:16+02:00 Mac installd[3141]: IFJS: Package Authoring Error: access to path "/Applications/zoom.us.app" requires <options allow-external-scripts='true'>
        2026-03-04 11:52:18+02:00 Mac installd[3141]: -[IFDInstallController(Private) _buildInstallPlanReturningError:]: location = file://localhost
        2026-03-04 11:52:20+02:00 Mac installd[3141]: Installed "Slack" ()
        2026-03-04 11:52:21+02:00 Mac installd[3141]: Install Failed: Error Domain=PKInstallErrorDomain Code=112
        """
        let cleaned = LogInspection.removeNoise(text, patterns: LogFile.installerNoise)

        #expect(!cleaned.contains("IFJS"))
        #expect(!cleaned.contains("_buildInstallPlanReturningError"))
        #expect(cleaned.contains("Installed \"Slack\""))
        // Real failures remain.
        #expect(cleaned.contains("Install Failed"))
        let summarised = LogInspection.summarize(cleaned, patterns: LogFile.installer.summaryPatterns)
        #expect(summarised.contains("Install Failed"))
        #expect(!summarised.contains("IFJS"))
    }

    @Test func noNoisePatternsLeavesTextAlone() {
        #expect(LogInspection.removeNoise("a\nb", patterns: []) == "a\nb")
    }

    /// Hides PackageKit sandbox lines, which contain this app's bundle id.
    @Test func packageKitSandboxScaffoldingIsDroppedButOutcomesSurvive() {
        let text = """
        2026-03-04 12:31:04+02:00 Mac installd[3141]: PackageKit: Executing script "preinstall" in /Library/InstallerSandboxes/.PKInstallSandboxManager/E6FCC341/activeSandbox/Scripts/be.jordythery.applebusinessonboard.9bWoVD
        2026-03-04 12:31:05+02:00 Mac installd[3141]: PackageKit: Parent bundle be.jordythery.applebusinessonboard will be atomically shoved.
        2026-03-04 12:31:05+02:00 Mac installd[3141]: PackageKit: Writing receipt for be.jordythery.applebusinessonboard to /var/db/receipts
        """
        let cleaned = LogInspection.removeNoise(text, patterns: LogFile.installerNoise)
        #expect(!cleaned.contains("InstallerSandboxes"))
        #expect(!cleaned.contains("atomically shoved"))
        #expect(cleaned.contains("Writing receipt"), "an outcome, not plumbing")
    }

    /// Hides mobileassetd's softwareupdated connection errors.
    @Test func softwareUpdateDaemonChatterIsDropped() {
        let text = """
        Mar 14 18:05:40 test-mac mobileassetd[2718]: SUPreferenceManager: Connection proxy failure with error:Error Domain=NSCocoaErrorDomain Code=4099 "The connection to service named com.apple.softwareupdated was invalidated"
        Mar 14 18:05:40 test-mac mobileassetd[2718]: SUPreferenceManager: Failed to get object of required class: NSNumber for key: AutomaticDownload
        Mar 14 18:05:41 test-mac installd[3141]: Installed "Google Chrome" (141.0)
        """
        let cleaned = LogInspection.removeNoise(text, patterns: LogFile.installerNoise)
        #expect(!cleaned.contains("SUPreferenceManager"))
        #expect(cleaned.contains("Installed \"Google Chrome\""))
    }

    // MARK: - MDM tab

    /// The MDM tab reads mdmclient and ManagedClient from the unified log;
    /// the export keeps the `profiles` command too.
    @Test func mdmTabAndExportReadTheDeviceManagementEntries() {
        guard case .unifiedLog(let predicate) = LogFile.mdm.source else {
            Issue.record("the MDM tab must read the unified log")
            return
        }
        #expect(predicate == #"process == "mdmclient" OR subsystem == "com.apple.ManagedClient""#)
        #expect(LogInspection.mdmExportPredicate == predicate + #" OR process == "profiles""#,
                "the export collects what the tab shows, plus the profiles command")
        #expect(LogFile.mdm.resolvedURL() == nil, "the unified log has no file of its own")
    }

    /// `log show --style compact` output: the header goes, the type column
    /// sets the level, and the process and subsystem prefixes are removed.
    @Test func compactUnifiedLogLinesAreParsed() {
        let text = """
        Filtering the log data using "process == \"mdmclient\" OR subsystem == \"com.apple.ManagedClient\""
        Timestamp               Ty Process[PID:TID]
        2026-12-21 09:14:02.118 Df mdmclient[412:3021] [com.apple.ManagedClient:MDMDaemon] Processing server request: InstallEnterpriseApplication
        2026-12-21 09:14:05.540 E  mdmclient[412:3021] [com.apple.ManagedClient:MDMDaemon] Could not install the package: download timed out
        2026-12-21 09:14:08.002 Df ManagedClient[97:880] [com.apple.ManagedClient:Profiles] Installed configuration profile: Apple Business Onboard settings
        """
        let cleaned = LogInspection.removeNoise(text, patterns: LogFile.mdm.noisePatterns)
        let lines = LogInspection.lines(cleaned, levels: LogFile.mdm.levels)

        #expect(lines.count == 3)
        #expect(lines.map(\.time) == ["09:14:02", "09:14:05", "09:14:08"])
        #expect(lines[0].message == "Processing server request: InstallEnterpriseApplication")
        #expect(lines[0].level == .normal)
        #expect(lines[1].message.hasPrefix("Could not install the package"))
        #expect(lines[1].level == .error, "E in the type column is an error")
        #expect(lines[2].message.hasPrefix("Installed configuration profile"))

        let summarised = LogInspection.summarize(cleaned, patterns: LogFile.mdm.summaryPatterns)
        #expect(summarised.contains("Could not install the package"))
        #expect(summarised.contains("Installed configuration profile"))
    }

    /// The tab runs the same `log show` as the export, and a `log` that
    /// cannot run gives the reason instead of entries.
    @Test func mdmTabRunsLogShowAndToleratesFailure() async {
        let runner = FakeProcessRunner(results: [ProcessResult(
            exitCode: 0,
            standardOutput: "2026-12-21 09:14:02.118 Df mdmclient[412:3021] [com.apple.ManagedClient:MDMDaemon] Checking in\n",
            standardError: "",
            timedOut: false
        )])
        let tail = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: runner)
        #expect(tail.text.contains("Checking in"))
        #expect(tail.failure == nil)
        let arguments = runner.invocations.first?.arguments ?? []
        #expect(runner.invocations.first?.executable == "/usr/bin/log")
        #expect(arguments.starts(with: ["show", "--last", "60m", "--predicate", LogInspection.mdmPredicate]))
        #expect(arguments.suffix(2) == ["--style", "compact"])

        let failed = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: FailingRunner())
        #expect(failed.text.isEmpty)
        #expect(failed.failure == "no such executable")
    }

    /// An error exit or a time-out is reported with the first line of the
    /// error, so it does not look like an hour without activity. An empty
    /// hour has no failure.
    @Test func mdmTabReportsAFailedLogShow() async {
        let denied = FakeProcessRunner(results: [ProcessResult(
            exitCode: 64,
            standardOutput: "",
            standardError: "\nlog: Must be admin to run 'show' command\nmore detail\n",
            timedOut: false
        )])
        let deniedTail = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: denied)
        #expect(deniedTail.text.isEmpty)
        #expect(deniedTail.failure == "log: Must be admin to run 'show' command")

        let silent = FakeProcessRunner(results: [ProcessResult(
            exitCode: 1, standardOutput: "", standardError: "", timedOut: false
        )])
        #expect(await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: silent).failure
            == "log show exited with code 1")

        let slow = FakeProcessRunner(results: [ProcessResult(
            exitCode: 15, standardOutput: "", standardError: "", timedOut: true
        )])
        #expect(await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: slow).failure
            == "log show did not finish within 20 seconds")

        let quiet = FakeProcessRunner(results: [ProcessResult(
            exitCode: 0, standardOutput: "", standardError: "", timedOut: false
        )])
        let quietTail = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: quiet)
        #expect(quietTail.text.isEmpty)
        #expect(quietTail.failure == nil, "an empty hour is not a failure")
    }

    /// A read that times out after returning entries keeps them, with the
    /// failure: the tab shows the error above the entries.
    @Test func mdmTabKeepsEntriesFromATimedOutRead() async {
        let runner = FakeProcessRunner(results: [ProcessResult(
            exitCode: 15,
            standardOutput: "2026-12-21 09:14:02.118 Df mdmclient[412:3021] [com.apple.ManagedClient:MDMDaemon] Checking in\n",
            standardError: "",
            timedOut: true
        )])
        let tail = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, runner: runner)
        #expect(tail.text.contains("Checking in"))
        #expect(tail.failure == "log show did not finish within 20 seconds")
        #expect(!LogInspection.lines(tail.text, levels: LogFile.mdm.levels).isEmpty)
    }

    /// Only the end of a long unified log is shown, starting on a whole line.
    @Test func mdmTabKeepsTheEndOfALongLog() async {
        let lines = (1...200).map { "2026-12-21 09:14:02.118 Df mdmclient[412:3021] entry \($0)" }
        let runner = FakeProcessRunner(results: [ProcessResult(
            exitCode: 0, standardOutput: lines.joined(separator: "\n"), standardError: "", timedOut: false
        )])
        let text = await LogInspection.unifiedLogTail(predicate: LogInspection.mdmPredicate, maxBytes: 1_000, runner: runner).text
        #expect(text.utf8.count <= 1_000)
        #expect(text.hasSuffix("entry 200"))
        #expect(text.hasPrefix("2026-12-21"), "no partial first line")
    }

    // MARK: - Resolving log locations

    /// A missing log file is not an error.
    @Test func missingLogResolvesToNothingRatherThanAnEmptyPath() {
        let absent = LogFile(
            id: "x", title: "X",
            source: .file(URL(filePath: "/var/log/does-not-exist-\(UUID().uuidString).log"))
        )
        #expect(absent.resolvedURL() == nil)
    }

    /// The MDM log file is written even when `log` fails.
    @Test func mdmCaptureAlwaysWritesAFile() async throws {
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: "mdm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let written = await LogInspection.captureMDMLog(
            into: folder,
            runner: FailingRunner()
        )
        #expect(written.lastPathComponent == "mdm-unified-log.txt")
        let body = try String(contentsOf: written, encoding: .utf8)
        #expect(body.contains("could not run /usr/bin/log"))
    }

    // MARK: - Line parsing

    /// The expected local time, independent of the test machine's zone.
    private func localClock(of iso: String) -> String {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        let date = fractional.date(from: iso) ?? plain.date(from: iso)!

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    /// ISO 8601 with milliseconds and Z.
    @Test func parsesOurISO8601Lines() {
        let lines = LogInspection.lines("2026-03-04T09:41:37.895Z onboardd run starting")
        #expect(lines.count == 1)
        #expect(lines[0].time == localClock(of: "2026-03-04T09:41:37.895Z"))
        #expect(lines[0].message == "onboardd run starting")
        #expect(lines[0].level == .normal)
    }

    /// UTC times are shown in local time.
    @Test func zoneQualifiedTimesAreShownInThisMacsTime() {
        let utc = LogInspection.lines("2026-03-04T09:41:37.895Z onboardd run starting")[0].time
        let offset = LogInspection.lines("2026-03-04T11:41:37.895+02:00 onboardd run starting")[0].time
        #expect(utc == offset, "the same instant in two notations must render identically")

        // Installomator times have no zone and are shown unchanged.
        let bare = LogInspection.lines("2026-03-04 02:41:39 : REQ : label : Downloading")[0].time
        #expect(bare == "02:41:39")
    }

    /// Installomator's `: LEVEL : label :` prefix is removed.
    @Test func stripsInstallomatorScaffolding() {
        let lines = LogInspection.lines(
            "2026-03-04 02:41:39 : REQ   : slack : Downloading https://slack.com/ssb/download-osx-universal"
        )
        #expect(lines[0].time == "02:41:39")
        #expect(lines[0].message == "Downloading https://slack.com/ssb/download-osx-universal")
    }

    @Test func stripsInstallLogProcessPrefix() {
        let lines = LogInspection.lines(
            "2026-03-04 15:12:45+02:00 test-mac installd[3141]: PackageKit: Registered bundle"
        )
        #expect(lines[0].time == localClock(of: "2026-03-04T15:12:45+02:00"))
        #expect(lines[0].message == "PackageKit: Registered bundle")
    }

    /// Hour-only offsets (`+02`, `-07`) are parsed.
    @Test func hourOnlyZoneOffsetsAreParsed() {
        let lines = LogInspection.lines(
            "2026-03-05 10:27:22-07 test-mac installer[4242]: PackageKit: Registered bundle"
        )
        #expect(lines[0].time == localClock(of: "2026-03-05T10:27:22-07:00"))
        #expect(lines[0].message == "PackageKit: Registered bundle")
    }

    /// Paths containing "Error" do not mark a line as an error.
    @Test func thirdPartyLinesAreOnlyRedWhenTheyReallyFail() {
        let benign = LogInspection.lines("""
        2026-03-05 10:27:22-07 test-mac installer[4242]: PackageKit: Registered bundle file:///Applications/Example.app/Contents/SharedSupport/Vendor%20Error%20Reporting.app/ for uid 0
        2026-03-05 10:27:46-07 test-mac installd[3140]: Installed "Google Chrome" ()
        """)
        #expect(benign.allSatisfy { $0.level == .normal }, "\(benign.map(\.level))")

        let real = LogInspection.lines("""
        2026-03-05 10:27:22-07 test-mac installer[4242]: Error Domain=NSPOSIXErrorDomain Code=2 "No such file or directory"
        2026-03-05 10:27:22-07 test-mac installer[4242]: failed to open package
        """)
        #expect(real.allSatisfy { $0.level == .error }, "\(real.map(\.level))")
    }

    /// Syslog-style lines are parsed.
    @Test func syslogStyleLinesAreParsed() {
        let lines = LogInspection.lines(
            "Mar 15 16:40:12 test-mac installd[777]: PackageKit: Writing receipt for our.pkg"
        )
        #expect(lines[0].time == "16:40:12")
        #expect(lines[0].message == "PackageKit: Writing receipt for our.pkg")
    }

    /// Errors with code 0 are not errors.
    @Test func errorObjectsWithCodeZeroAreNotFailures() {
        let lines = LogInspection.lines(
            #"Mar 15 16:40:12 test-mac proc[777]: Created the folder /System/Volumes/Preboot for com.apple.Boot.plist (error Error Domain=NSPOSIXErrorDomain Code=0 "Undefined error: 0")"#
        )
        #expect(lines[0].level == .normal)

        // A non-zero code is.
        let real = LogInspection.lines(
            #"Mar 15 16:43:05 test-mac proc[777]: SUScan: Error encountered in scan: Error Domain=NSURLErrorDomain Code=-1009"#
        )
        #expect(real[0].level == .error)
    }

    /// This app's wording marks errors in its own log.
    @Test func ourOwnPhrasingStillColours() {
        let ours = LogInspection.lines(
            """
            2026-03-04T09:41:37.895Z item privileges: failed
            2026-03-04T09:41:38.895Z could not record acknowledgement
            2026-03-04T09:41:39.895Z warn endpoint unreachable
            2026-03-04T09:41:40.895Z computer named "CONTOSO-123DEF" from template
            """,
            levels: .ourPhrasing
        )
        #expect(ours.map(\.level) == [.error, .error, .warning, .normal])

        // In other logs only explicit markers count.
        let strict = LogInspection.lines("2026-03-04T09:41:38.895Z could not record acknowledgement")
        #expect(strict[0].level == .normal)
    }

    /// Installomator's level label takes precedence.
    @Test func explicitLevelsAreLiftedForColour() {
        let error = LogInspection.lines("2026-03-04 02:41:39 : ERROR : label : could not download")
        #expect(error[0].level == .error)

        let warn = LogInspection.lines("2026-03-04 02:41:40 : WARN  : label : retrying")
        #expect(warn[0].level == .warning)

        let ordinary = LogInspection.lines("2026-03-04 02:41:41 : REQ   : label : Downloading")
        #expect(ordinary[0].level == .normal)
    }

    @Test func blankLinesAreDropped() {
        #expect(LogInspection.lines("\n\n  \n").isEmpty)
    }

    /// Lines in unknown formats are kept.
    @Test func unrecognisedLinesSurviveWhole() {
        let lines = LogInspection.lines("################## Start Installomator v. 10.10beta")
        #expect(lines.count == 1)
        #expect(lines[0].time == nil)
        #expect(lines[0].message.contains("Start Installomator"))
    }
}

@Suite struct SetupAssistantPanelTests {
    private func window(
        owner: String,
        x: CGFloat = 0,
        y: CGFloat = 0,
        width: CGFloat,
        height: CGFloat
    ) -> [String: Any] {
        [
            kCGWindowOwnerName as String: owner,
            kCGWindowBounds as String: ["X": x, "Y": y, "Width": width, "Height": height] as [String: CGFloat],
        ]
    }

    /// A full-screen Setup Assistant window is the backdrop, not a panel.
    @Test func setupAssistantsFullScreenBackdropIsNotAPanel() {
        let screen = CGRect(x: 0, y: 0, width: 1710, height: 1107)
        #expect(SetupAssistantPanel.frame(
            fromWindowList: [window(owner: "Setup Assistant", x: 0, y: 33, width: 1710, height: 1074)],
            screen: screen
        ) == nil)

        // The window is the fallback size, centred.
        let placed = SetupAssistantPanel.windowFrame(matching: nil, screen: screen)
        #expect(placed.size == SetupAssistantPanel.fallbackSize)
        #expect(placed.midX == 855)
        #expect(placed.midY == 553.5)
    }

    /// A card-sized Setup Assistant window is matched.
    @Test func findsACardSizedWindowIfThereIsOne() {
        let frame = SetupAssistantPanel.frame(
            fromWindowList: [
                window(owner: "Finder", width: 1200, height: 800),
                window(owner: "Setup Assistant", x: 320, y: 100, width: 800, height: 600),
            ],
            screen: CGRect(x: 0, y: 0, width: 1710, height: 1107)
        )
        #expect(frame == CGRect(x: 320, y: 100, width: 800, height: 600))
    }

    /// Small helper windows are ignored.
    @Test func ignoresItsSmallHelperWindows() {
        let frame = SetupAssistantPanel.frame(
            fromWindowList: [
                window(owner: "Setup Assistant", width: 1, height: 1),
                window(owner: "Setup Assistant", width: 120, height: 40),
                window(owner: "Setup Assistant", x: 501, y: 287, width: 798, height: 595),
            ],
            screen: CGRect(x: 0, y: 0, width: 1800, height: 1169)
        )
        #expect(frame == CGRect(x: 501, y: 287, width: 798, height: 595))
    }

    /// The largest non-backdrop window wins.
    @Test func picksTheLargestCandidateThatIsNotTheBackdrop() {
        let frame = SetupAssistantPanel.frame(
            fromWindowList: [
                window(owner: "SetupAssistant", width: 600, height: 400),
                window(owner: "SetupAssistant", width: 900, height: 700),
                window(owner: "SetupAssistant", width: 1700, height: 1000),
            ],
            screen: CGRect(x: 0, y: 0, width: 1710, height: 1107)
        )
        #expect(frame?.size == CGSize(width: 900, height: 700))
    }

    @Test func noSetupAssistantMeansNoAnswer() {
        let screen = CGRect(x: 0, y: 0, width: 1710, height: 1107)
        #expect(SetupAssistantPanel.frame(
            fromWindowList: [window(owner: "Finder", width: 1200, height: 800)],
            screen: screen
        ) == nil)
        #expect(SetupAssistantPanel.frame(fromWindowList: [], screen: screen) == nil)
    }

    @Test func malformedEntriesAreSkipped() {
        let frame = SetupAssistantPanel.frame(
            fromWindowList: [
                [kCGWindowOwnerName as String: "Setup Assistant"],  // no bounds
                [kCGWindowBounds as String: ["Width": 800, "Height": 600] as [String: CGFloat]],  // no owner
                [  // no X/Y
                    kCGWindowOwnerName as String: "Setup Assistant",
                    kCGWindowBounds as String: ["Width": 900, "Height": 700] as [String: CGFloat],
                ],
                window(owner: "Setup Assistant", x: 10, y: 20, width: 800, height: 600),
            ],
            screen: CGRect(x: 0, y: 0, width: 1710, height: 1107)
        )
        #expect(frame == CGRect(x: 10, y: 20, width: 800, height: 600))
    }

    /// The census lists Setup Assistant's windows, for the log.
    @Test func censusListsEveryWindowIncludingTheBackdrop() {
        let census = SetupAssistantPanel.setupAssistantWindows(in: [
            window(owner: "Setup Assistant", x: 0, y: 33, width: 1710, height: 1074),
            window(owner: "Setup Assistant", width: 1, height: 1),
            window(owner: "Finder", width: 800, height: 600),
        ])
        #expect(census.count == 2)
        #expect(census.contains(CGRect(x: 0, y: 33, width: 1710, height: 1074)))
    }

    /// Queries the real window server; only checks that it returns.
    @Test func currentFrameAnswersWithoutCrashing() {
        if let frame = SetupAssistantPanel.currentFrame(screen: CGRect(x: 0, y: 0, width: 1800, height: 1169)) {
            #expect(frame.width >= 400)
            #expect(frame.height >= 300)
        }
        #expect(!SetupAssistantPanel.windowCensus().isEmpty)
    }

    // MARK: - Window placement

    /// Converts a measured panel: 287 pt from the top becomes 287 pt from
    /// the bottom (1169 − 287 − 595).
    @Test func placesTheWindowOnThePanel() {
        let frame = SetupAssistantPanel.windowFrame(
            matching: CGRect(x: 501, y: 287, width: 798, height: 595),
            screen: CGRect(x: 0, y: 0, width: 1800, height: 1169)
        )
        #expect(frame == CGRect(x: 501, y: 287, width: 798, height: 595))
    }

    /// Independent of screen size and menu bar height.
    @Test func placementFollowsTheScreenItIsGiven() {
        let frame = SetupAssistantPanel.windowFrame(
            matching: CGRect(x: 50, y: 40, width: 800, height: 700),
            screen: CGRect(x: 0, y: 0, width: 1000, height: 1000)
        )
        #expect(frame == CGRect(x: 50, y: 260, width: 800, height: 700))
    }

    /// A panel on a second display: x unchanged, y flipped using the
    /// primary display's height.
    @Test func panelOnASecondDisplayConvertsToo() {
        let frame = SetupAssistantPanel.windowFrame(
            matching: CGRect(x: 2100, y: 200, width: 800, height: 600),
            screen: CGRect(x: 0, y: 0, width: 1800, height: 1169)
        )
        #expect(frame == CGRect(x: 2100, y: 369, width: 800, height: 600))
    }

    /// Off-centre panels are matched exactly.
    @Test func offCentrePanelsAreMatchedNotRecentred() {
        let frame = SetupAssistantPanel.windowFrame(
            matching: CGRect(x: 0, y: 0, width: 800, height: 600),
            screen: CGRect(x: 0, y: 0, width: 1440, height: 900)
        )
        #expect(frame == CGRect(x: 0, y: 300, width: 800, height: 600))
    }

    /// Without Setup Assistant, the fallback size is centred.
    @Test func withoutAPanelTheFallbackIsCentred() {
        let frame = SetupAssistantPanel.windowFrame(
            matching: nil,
            screen: CGRect(x: 0, y: 0, width: 1800, height: 1169)
        )
        #expect(frame.size == SetupAssistantPanel.fallbackSize)
        #expect(frame.midX == 900)
        #expect(frame.midY == 584.5)
    }
}
