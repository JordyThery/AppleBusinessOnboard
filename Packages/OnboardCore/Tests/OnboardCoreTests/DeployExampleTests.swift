import Foundation
import Testing
@testable import OnboardCore

/// The example profiles in Deploy/ parse and validate.
@Suite struct DeployExampleTests {
    private var repoRoot: URL {
        // …/Packages/OnboardCore/Tests/OnboardCoreTests/DeployExampleTests.swift → repo root
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private let permissiveChecks = ConfigValidator.FileChecks { _ in (ownerUID: 0, permissions: 0o755) }

    @Test func preferenceFileExampleIsValid() throws {
        let url = repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.plist")
        let data = try Data(contentsOf: url)
        let root = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        let configuration = try ConfigLoader.parseAndValidate(root, fileChecks: permissiveChecks)
        #expect(configuration.provisioning?.items.count == 4)
        #expect(configuration.onboarding?.items.count == 4)
        #expect(configuration.organization?.name == "Contoso")
    }

    @Test func mobileconfigPayloadIsValid() throws {
        let configuration = try ConfigLoader.parseAndValidate(
            try mobileconfigSettings(),
            fileChecks: permissiveChecks
        )
        #expect(configuration.provisioning?.items.count == 4)
        #expect(configuration.onboarding?.items.count == 4)
    }

    /// Each `.mobileconfig` carries the same settings as its `.plist`.
    @Test func mobileconfigAndPlistCarryTheSameSettings() throws {
        let fromMobileconfig = try mobileconfigSettings()
        let fromPlist = try preferenceFileSettings()

        #expect(
            Set(fromMobileconfig.keys) == Set(fromPlist.keys),
            "top-level keys differ: mobileconfig \(Set(fromMobileconfig.keys).sorted()) vs plist \(Set(fromPlist.keys).sorted())"
        )
        // NSDictionary equality compares plist values correctly.
        #expect(
            (fromMobileconfig as NSDictionary) == (fromPlist as NSDictionary),
            "the mobileconfig payload and the preference file no longer match"
        )
    }

    /// The `.plist` is a complete document and the `.mobileconfig` a profile.
    @Test func deployFilesKeepTheShapeTheirUploadRouteExpects() throws {
        let plist = try Data(contentsOf: repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.plist"))
        let profile = try Data(contentsOf: repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.mobileconfig"))

        for data in [plist, profile] {
            // A BOM or leading whitespace breaks the upload.
            #expect(data.first == UInt8(ascii: "<"))
        }
        let parsedProfile = try PropertyListSerialization.propertyList(from: profile, format: nil) as? [String: Any]
        #expect(parsedProfile?["PayloadType"] as? String == "Configuration")
        #expect(parsedProfile?["PayloadScope"] as? String == "System", "must be device-scoped, or it lands under /Library/Managed Preferences/<user>/")
    }

    // MARK: - The annotated example profile

    @Test func examplePlistIsValid() throws {
        let configuration = try ConfigLoader.parseAndValidate(
            try settings(at: "Deploy/be.jordythery.applebusinessonboard.example.plist"),
            fileChecks: permissiveChecks
        )
        #expect(configuration.provisioning?.items.count == 6)
        #expect(configuration.onboarding?.items.count == 6)
        // Example items are optional, so the profile is safe to deploy.
        let items = (configuration.provisioning?.items.map(\.required) ?? [])
            + (configuration.onboarding?.items.map(\.required) ?? [])
        #expect(items.allSatisfy { $0 == false })
    }

    /// The example profile mentions every key the parser reads. Keys are
    /// taken from the parser's source.
    @Test func exampleProfileDocumentsEveryKeyTheParserReads() throws {
        let keys = try parserKeys()
        #expect(keys.count >= 60, "the key extraction stopped working; it found only \(keys.count)")

        let url = repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.example.plist")
        let text = try String(contentsOf: url, encoding: .utf8)
        let present = try keysPresent(in: settings(at: "Deploy/be.jordythery.applebusinessonboard.example.plist"))

        // Commented out in the example: a placeholder `sha256` would fail,
        // and a live `deviceNameTemplate` would rename test Macs.
        let intentionallyCommentedOut: Set<String> = [
            "sha256", "deviceNameTemplate",
        ]
        // Accepted so older profiles stay valid, but without effect: only
        // described in a comment, never set.
        let acceptedWithoutEffect: Set<String> = ["mode"]

        for key in keys {
            if acceptedWithoutEffect.contains(key) {
                #expect(text.contains("\(key)  "), "the example profile never describes `\(key)`")
                #expect(!present.contains(key), "`\(key)` has no effect and should not be set in the example")
                continue
            }
            #expect(text.contains("<key>\(key)</key>"), "the example profile never mentions `\(key)`")
            if !intentionallyCommentedOut.contains(key) {
                #expect(present.contains(key), "`\(key)` is only in a comment — it should be live in the example profile")
            }
        }
    }

    @Test func exampleMobileconfigCarriesTheSameSettings() throws {
        let fromProfile = try payload(of: "Deploy/be.jordythery.applebusinessonboard.example.mobileconfig")
        let fromPlist = try settings(at: "Deploy/be.jordythery.applebusinessonboard.example.plist")

        #expect(
            Set(fromProfile.keys) == Set(fromPlist.keys),
            "top-level keys differ: profile \(Set(fromProfile.keys).sorted()) vs plist \(Set(fromPlist.keys).sorted())"
        )
        #expect(
            (fromProfile as NSDictionary) == (fromPlist as NSDictionary),
            "the example mobileconfig and example plist no longer match — regenerate with Scripts/make-example-profile.sh"
        )
    }

    @Test func exampleFilesKeepTheShapeTheirUploadRouteExpects() throws {
        let plist = try Data(contentsOf: repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.example.plist"))
        let profile = try Data(contentsOf: repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.example.mobileconfig"))
        for data in [plist, profile] {
            #expect(data.first == UInt8(ascii: "<"), "a BOM or leading whitespace breaks the upload")
        }
        let parsed = try PropertyListSerialization.propertyList(from: profile, format: nil) as? [String: Any]
        #expect(parsed?["PayloadType"] as? String == "Configuration")
        #expect(parsed?["PayloadScope"] as? String == "System")
    }

    // MARK: - Helpers

    /// `PlistDecoder`'s accessors, read from its source.
    private func decoderAccessors() throws -> [String] {
        let source = try String(
            contentsOf: repoRoot.appending(path: "Packages/OnboardCore/Sources/OnboardCore/Config/PlistDecoding.swift"),
            encoding: .utf8
        )
        let declaration = /func ([a-zA-Z]+)\(_ key: String\)/
        let names = Set(source.matches(of: declaration).map { String($0.output.1) })
        // Longest first, so `string` does not match `stringArray`.
        return names.sorted { ($0.count, $0) > ($1.count, $1) }
    }

    /// Keys read by the parser: `PlistDecoder` accessors and
    /// `parseURLList(_:key:)`.
    private func parserKeys() throws -> Set<String> {
        let directory = repoRoot.appending(path: "Packages/OnboardCore/Sources/OnboardCore/Config")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }

        let accessors = try decoderAccessors()
        #expect(accessors.count >= 12, "accessor extraction found only \(accessors.count)")
        let accessor = try Regex("(?:\(accessors.joined(separator: "|")))\\(\"([A-Za-z0-9_]+)\"\\)")
        let keyLabel = /key:\s*"([A-Za-z0-9_]+)"/

        var keys: Set<String> = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: accessor) {
                if let captured = match[1].substring { keys.insert(String(captured)) }
            }
            for match in source.matches(of: keyLabel) {
                keys.insert(String(match.output.1))
            }
        }
        return keys
    }

    /// Every Installomator label in Deploy/ exists in the bundled
    /// Installomator. validate-config checks only a label's shape, and an
    /// unknown label fails the item on every Mac.
    @Test func deployLabelsExistInBundledInstallomator() throws {
        let script = try String(
            contentsOf: repoRoot.appending(path: "Vendor/Installomator/Installomator.sh"),
            encoding: .utf8
        )
        // Labels start a line in Installomator's case statement: `name)`,
        // or `name|\` when several labels share one block.
        let labelLine = /(?m)^([a-z0-9_-]+)(?:\)|\|\\)\s*$/
        let known = Set(script.matches(of: labelLine).map { String($0.output.1) })
        #expect(known.count > 500, "the label extraction stopped working; it found only \(known.count)")

        for path in [
            "Deploy/be.jordythery.applebusinessonboard.plist",
            "Deploy/be.jordythery.applebusinessonboard.example.plist",
        ] {
            let labels = installomatorLabels(in: try settings(at: path))
            #expect(!labels.isEmpty, "\(path) has no Installomator items")
            for label in labels {
                #expect(known.contains(label), "\(path): Installomator has no label `\(label)`")
            }
        }
    }

    /// The `label` of every installomator item in a plist.
    private func installomatorLabels(in value: Any) -> [String] {
        if let dictionary = value as? [String: Any] {
            var labels = dictionary.values.flatMap { installomatorLabels(in: $0) }
            if dictionary["kind"] as? String == "installomator", let label = dictionary["label"] as? String {
                labels.append(label)
            }
            return labels
        }
        if let array = value as? [Any] {
            return array.flatMap { installomatorLabels(in: $0) }
        }
        return []
    }

    /// All dictionary keys in a plist.
    private func keysPresent(in value: Any) throws -> Set<String> {
        var found: Set<String> = []
        if let dictionary = value as? [String: Any] {
            for (key, child) in dictionary {
                found.insert(key)
                found.formUnion(try keysPresent(in: child))
            }
        } else if let array = value as? [Any] {
            for child in array {
                found.formUnion(try keysPresent(in: child))
            }
        }
        return found
    }

    private func settings(at path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appending(path: path))
        return try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
    }

    private func payload(of path: String) throws -> [String: Any] {
        try SettingsProfileTests.unwrappedSettings(of: settings(at: path))
    }

    private func preferenceFileSettings() throws -> [String: Any] {
        let url = repoRoot.appending(path: "Deploy/be.jordythery.applebusinessonboard.plist")
        let data = try Data(contentsOf: url)
        return try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
    }

    private func mobileconfigSettings() throws -> [String: Any] {
        try payload(of: "Deploy/be.jordythery.applebusinessonboard.mobileconfig")
    }
}

/// The managed-preferences format Apple Business accepts, and unwrapping it
/// for `validate-config --path`.
@Suite struct SettingsProfileTests {
    private static let domain = ServiceIdentity.preferencesDomain

    /// Reads the settings the way the profile's shape is specified, without
    /// using `SettingsProfile`, so the two check each other.
    static func unwrappedSettings(of profile: [String: Any]) throws -> [String: Any] {
        #expect(profile["PayloadType"] as? String == "Configuration")
        let payloads = try #require(profile["PayloadContent"] as? [[String: Any]])
        #expect(payloads.count == 1, "one payload: the settings")
        let payload = try #require(payloads.first)
        #expect(
            payload["PayloadType"] as? String == "com.apple.ManagedClient.preferences",
            "Apple Business only accepts the settings as a managed-preferences payload"
        )
        let content = try #require(payload["PayloadContent"] as? [String: Any])
        #expect(Set(content.keys) == [domain], "the payload sets only this app's domain")
        let entry = try #require(content[domain] as? [String: Any])
        let forced = try #require(entry["Forced"] as? [[String: Any]])
        #expect(forced.count == 1)
        let settings = try #require(forced.first?["mcx_preference_settings"] as? [String: Any])

        #expect((try? SettingsProfile.settings(fromProfile: profile) as NSDictionary) == settings as NSDictionary)
        return settings
    }

    private static func profile(wrapping settings: [String: Any], type: String = SettingsProfile.payloadType) -> [String: Any] {
        [
            "PayloadType": "Configuration",
            "PayloadContent": [[
                "PayloadType": type,
                "PayloadContent": [domain: ["Forced": [["mcx_preference_settings": settings]]]],
            ] as [String: Any]],
        ]
    }

    private static var minimal: [String: Any] { [
        "schemaVersion": 1,
        "provisioning": ["items": [["id": "pause", "kind": "wait", "seconds": 1] as [String: Any]]] as [String: Any],
    ] }

    @Test func aSettingsProfileIsUnwrappedForValidation() throws {
        let unwrapped = try ConfigLoader.unwrappingProfile(Self.profile(wrapping: Self.minimal), path: "/tmp/p.mobileconfig")
        #expect(unwrapped as NSDictionary == Self.minimal as NSDictionary)
        let configuration = try ConfigLoader.parseAndValidate(unwrapped)
        #expect(configuration.provisioning?.items.count == 1, "the wrapped profile no longer reads as 0 items")
    }

    @Test func bareSettingsAreValidatedAsTheyAre() throws {
        let root = try ConfigLoader.unwrappingProfile(Self.minimal, path: "/tmp/s.plist")
        #expect(root as NSDictionary == Self.minimal as NSDictionary)
    }

    /// A profile in another format names what it found instead of
    /// validating as an empty configuration.
    @Test func aProfileWithoutManagedPreferencesIsRefused() {
        var legacy = Self.profile(wrapping: Self.minimal)
        legacy["PayloadContent"] = [["PayloadType": Self.domain, "schemaVersion": 1] as [String: Any]]

        do {
            _ = try ConfigLoader.unwrappingProfile(legacy, path: "/tmp/old.mobileconfig")
            Issue.record("a profile without a managed-preferences payload must be refused")
        } catch let error as ConfigLoadError {
            #expect(error.description.hasPrefix("/tmp/old.mobileconfig: "))
            #expect(error.description.contains("com.apple.ManagedClient.preferences"))
            #expect(error.description.contains("payload types: \(Self.domain)"))
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func malformedManagedPreferencesAreNamed() {
        var noForced = Self.profile(wrapping: Self.minimal)
        noForced["PayloadContent"] = [[
            "PayloadType": SettingsProfile.payloadType,
            "PayloadContent": [Self.domain: ["Set-Once": [["mcx_preference_settings": Self.minimal]]]],
        ] as [String: Any]]
        #expect(throws: SettingsProfile.UnwrapError.malformedSettingsPayload("\(Self.domain) has no Forced array")) {
            try SettingsProfile.settings(fromProfile: noForced)
        }

        var twice = Self.profile(wrapping: Self.minimal)
        let payloads = twice["PayloadContent"] as! [[String: Any]]
        twice["PayloadContent"] = payloads + payloads
        #expect(throws: SettingsProfile.UnwrapError.severalSettingsPayloads(2)) {
            try SettingsProfile.settings(fromProfile: twice)
        }
    }

    /// Other managed-preferences payloads in the same profile are ignored.
    @Test func otherDomainsAreIgnored() throws {
        var profile = Self.profile(wrapping: Self.minimal)
        let other: [String: Any] = [
            "PayloadType": SettingsProfile.payloadType,
            "PayloadContent": ["com.example.other": ["Forced": [["mcx_preference_settings": ["a": 1]]]]],
        ]
        profile["PayloadContent"] = [other] + (profile["PayloadContent"] as! [[String: Any]])
        #expect(try SettingsProfile.settings(fromProfile: profile) as NSDictionary == Self.minimal as NSDictionary)
    }
}
