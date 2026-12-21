import Foundation

/// The settings profile uploaded to Apple Business: a configuration profile
/// with one managed-preferences payload. macOS writes the settings inside it
/// to /Library/Managed Preferences/<domain>.plist; this type reads them back
/// out of the profile itself, so `validate-config --path` checks the file
/// that is uploaded.
///
///     PayloadContent = [{
///         PayloadType    = com.apple.ManagedClient.preferences
///         PayloadContent = {
///             <domain> = { Forced = [{ mcx_preference_settings = { …settings… } }] }
///         }
///     }]
public enum SettingsProfile {
    public static let payloadType = "com.apple.ManagedClient.preferences"

    /// Why a profile holds no usable settings.
    public enum UnwrapError: Error, Equatable, Sendable, CustomStringConvertible {
        /// No managed-preferences payload for the domain.
        case noSettingsPayload(foundTypes: [String])
        /// The domain's entry is not a `Forced` array with one
        /// `mcx_preference_settings` dictionary.
        case malformedSettingsPayload(String)
        /// More than one payload sets the domain.
        case severalSettingsPayloads(Int)

        public var description: String {
            switch self {
            case .noSettingsPayload(let types):
                let found = types.isEmpty ? "no payloads" : "payload types: \(types.joined(separator: ", "))"
                return "the profile has no \(SettingsProfile.payloadType) payload for "
                    + "\(ServiceIdentity.preferencesDomain) (\(found)). "
                    + "Apple Business only accepts the settings as managed preferences; "
                    + "regenerate the profile as described in Docs/GettingStarted.md"
            case .malformedSettingsPayload(let detail):
                return "the \(SettingsProfile.payloadType) payload is malformed: \(detail)"
            case .severalSettingsPayloads(let count):
                return "\(count) payloads set \(ServiceIdentity.preferencesDomain); keep one"
            }
        }
    }

    /// Whether a plist is a configuration profile rather than bare settings.
    public static func isProfile(_ root: [String: Any]) -> Bool {
        root["PayloadType"] as? String == "Configuration" && root["PayloadContent"] is [Any]
    }

    /// The settings dictionary from a profile in the managed-preferences
    /// format.
    public static func settings(
        fromProfile root: [String: Any],
        domain: String = ServiceIdentity.preferencesDomain
    ) throws(UnwrapError) -> [String: Any] {
        let payloads = (root["PayloadContent"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        let matching = payloads.filter { payload in
            payload["PayloadType"] as? String == payloadType
                && (payload["PayloadContent"] as? [String: Any])?[domain] != nil
        }

        guard let payload = matching.first else {
            throw .noSettingsPayload(foundTypes: payloads.compactMap { $0["PayloadType"] as? String })
        }
        guard matching.count == 1 else {
            throw .severalSettingsPayloads(matching.count)
        }

        let content = payload["PayloadContent"] as? [String: Any]
        guard let entry = content?[domain] as? [String: Any] else {
            throw .malformedSettingsPayload("\(domain) is not a dictionary")
        }
        guard let forced = entry["Forced"] as? [Any] else {
            throw .malformedSettingsPayload("\(domain) has no Forced array")
        }
        guard forced.count == 1 else {
            throw .malformedSettingsPayload("Forced holds \(forced.count) entries instead of 1")
        }
        guard let settings = (forced[0] as? [String: Any])?["mcx_preference_settings"] as? [String: Any] else {
            throw .malformedSettingsPayload("Forced[0] has no mcx_preference_settings dictionary")
        }
        return settings
    }
}
