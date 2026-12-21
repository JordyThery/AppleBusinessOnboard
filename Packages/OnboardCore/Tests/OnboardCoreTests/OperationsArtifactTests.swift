import Foundation
import Testing
@testable import OnboardCore

/// The background-items profile, which the app itself never exercises.
@Suite struct OperationsArtifactTests {
    private var repoRoot: URL {
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    /// Labels from the launchd plists.
    private func installedLabels() throws -> [String] {
        let directory = repoRoot.appending(path: "LaunchServices")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "plist" }
        return try files.map { url in
            let plist = try PropertyListSerialization.propertyList(
                from: try Data(contentsOf: url), format: nil
            ) as? [String: Any]
            return plist?["Label"] as? String ?? ""
        }
    }

    @Test func loginItemsProfileApprovesEveryJobWeInstall() throws {
        let url = repoRoot.appending(path: "Deploy/managed-login-items.mobileconfig")
        let profile = try #require(
            try PropertyListSerialization.propertyList(from: try Data(contentsOf: url), format: nil) as? [String: Any]
        )
        // Device scope only.
        #expect(profile["PayloadType"] as? String == "Configuration")
        #expect(profile["PayloadScope"] as? String == "System")

        let payloads = try #require(profile["PayloadContent"] as? [[String: Any]])
        let payload = try #require(payloads.first)
        #expect(payload["PayloadType"] as? String == "com.apple.servicemanagement")

        let rules = try #require(payload["Rules"] as? [[String: String]])
        #expect(rules.allSatisfy { $0["Comment"]?.isEmpty == false }, "each rule should say what it is for")

        let prefixes = rules.filter { $0["RuleType"] == "LabelPrefix" }.compactMap { $0["RuleValue"] }
        let labels = try installedLabels()
        #expect(!labels.isEmpty)
        for label in labels {
            #expect(
                prefixes.contains { label.hasPrefix($0) },
                "no rule approves `\(label)` — the user would be asked about it and could switch it off"
            )
        }
    }

}
