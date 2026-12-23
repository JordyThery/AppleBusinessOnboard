import Foundation
import Testing
@testable import OnboardCLI
@testable import OnboardCore

/// What validate-config prints. An empty file gets a warning, never an
/// error. A `.mobileconfig` in the managed-preferences format is read
/// directly; any other profile, or a single payload, is refused with a
/// reason.
@Suite struct ValidateConfigReportTests {
    private let permissiveChecks = ConfigValidator.FileChecks { _ in (ownerUID: 0, permissions: 0o755) }

    private var repoRoot: URL {
        URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Reads a file as `validate-config --path` does.
    private func load(_ root: [String: Any]) throws -> Configuration {
        try ConfigLoader.parseAndValidate(
            ConfigLoader.unwrappingProfile(root, path: "/tmp/check.mobileconfig"),
            fileChecks: permissiveChecks
        )
    }

    private func load(_ name: String) throws -> Configuration {
        let data = try Data(contentsOf: repoRoot.appending(path: "Deploy/\(name)"))
        let root = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        return try load(root)
    }

    /// The reason a file is refused, as printed.
    private func refusal(_ root: [String: Any]) -> String? {
        do {
            _ = try load(root)
            return nil
        } catch {
            return (error as? ConfigLoadError)?.description
        }
    }

    private let settings: [String: Any] = ["schemaVersion": 1, "organization": ["name": "Contoso"]]

    @Test func theUploadedMobileconfigIsReadDirectly() throws {
        let lines = ValidateConfig.report(for: try load("be.jordythery.applebusinessonboard.mobileconfig"))
        #expect(lines == ["OK — schemaVersion 1, 4 provisioning item(s), 4 onboarding item(s)"])
    }

    @Test func aConfiguredFilePrintsNoExtraWarning() throws {
        let lines = ValidateConfig.report(for: try load("be.jordythery.applebusinessonboard.plist"))
        #expect(lines == ["OK — schemaVersion 1, 4 provisioning item(s), 4 onboarding item(s)"])
    }

    @Test func anEmptySettingsFileSaysNothingIsConfigured() throws {
        let lines = ValidateConfig.report(for: try load(settings))
        #expect(lines.contains { $0.hasPrefix("warning: nothing is configured") })
        #expect(!lines.contains { $0.contains(".mobileconfig") })
    }

    /// For example a profile with the settings in a custom payload of
    /// their own type, which Apple Business does not accept.
    @Test func aProfileInAnotherFormatIsRefusedWithALinkToThisRepository() throws {
        let profile: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadContent": [settings.merging(["PayloadType": ServiceIdentity.preferencesDomain]) { old, _ in old }],
        ]
        let reason = try #require(refusal(profile))
        #expect(reason.contains("no com.apple.ManagedClient.preferences payload"))
        #expect(reason.contains("payload types: \(ServiceIdentity.preferencesDomain)"))
        #expect(reason.contains("https://github.com/JordyThery/AppleBusinessOnboard/blob/main/Docs/GettingStarted.md#wrap-as-a-profile"))
    }

    /// A payload taken out of a profile is not validated as empty settings.
    @Test func aSinglePayloadSaysToValidateTheWholeProfile() throws {
        let payload: [String: Any] = [
            "PayloadType": SettingsProfile.payloadType,
            "PayloadContent": [ServiceIdentity.preferencesDomain: ["Forced": [["mcx_preference_settings": settings]]]],
        ]
        let reason = try #require(refusal(payload))
        #expect(reason.contains("single com.apple.ManagedClient.preferences payload"))
        #expect(reason.contains("validate the .mobileconfig you upload"))
    }

    @Test func aProfileWithoutItsPayloadTypeIsRefused() throws {
        let reason = try #require(refusal(["PayloadContent": [Any]()]))
        #expect(reason.contains("no PayloadType Configuration"))
        #expect(reason.contains(SettingsProfile.wrapDocs))
    }
}
