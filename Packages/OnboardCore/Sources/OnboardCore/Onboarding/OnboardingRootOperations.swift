import CryptoKit
import Foundation

/// The daemon's implementation of the onboarding root operations. The item and
/// URL are resolved from the daemon's own configuration. Errors are returned in
/// the reply, not thrown, so they cross XPC.
public struct OnboardingRootOperations: Sendable {
    public var loadConfiguration: @Sendable () throws -> Configuration
    /// Downloads to a temporary file and returns its URL.
    public var download: @Sendable (URL) async throws -> URL
    public var fileManager: FileManager { .default }

    public init(
        loadConfiguration: @escaping @Sendable () throws -> Configuration,
        download: @escaping @Sendable (URL) async throws -> URL = { url in
            let (file, response) = try await URLSession.shared.download(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            return file
        }
    ) {
        self.loadConfiguration = loadConfiguration
        self.download = download
    }

    // MARK: - Wallpaper

    public func fetchWallpaper(itemID: String, sourceIndex: Int) async -> RootOperationReply {
        guard let item = onboardingItem(itemID),
              case .wallpaper(let spec) = item.kind,
              spec.sources.indices.contains(sourceIndex)
        else {
            return RootOperationReply(ok: false, message: "no such wallpaper source in the configuration")
        }
        guard case .remote(let url) = spec.sources[sourceIndex] else {
            // Local sources need no download.
            return RootOperationReply(ok: true, value: WallpaperLocation.destination(for: spec.sources[sourceIndex]).path)
        }

        let destination = WallpaperLocation.destination(for: spec.sources[sourceIndex])
        do {
            let temporary = try await download(url)
            defer { try? fileManager.removeItem(at: temporary) }

            // Verified before the file is moved into place.
            if let expected = spec.sha256 {
                let actual = try Hashing.sha256(of: temporary)
                guard actual == expected.lowercased() else {
                    return RootOperationReply(ok: false, message: "wallpaper hash mismatch")
                }
            }

            try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: temporary, to: destination)
            // Readable by all users, writable only by root.
            try fileManager.setAttributes([
                .posixPermissions: 0o644,
                .ownerAccountID: 0,
                .groupOwnerAccountID: 0,
            ], ofItemAtPath: destination.path)
            OnboardLog.daemon.notice("wallpaper downloaded to \(destination.path, privacy: .public)")
            return RootOperationReply(ok: true, value: destination.path)
        } catch {
            OnboardLog.daemon.error("wallpaper download failed: \(error.localizedDescription, privacy: .public)")
            return RootOperationReply(ok: false, message: error.localizedDescription)
        }
    }

    // MARK: - Shared

    private func onboardingItem(_ id: String) -> OnboardingItem? {
        (try? loadConfiguration())?.onboarding?.items.first { $0.id == id }
    }

}

/// The XPC client implements the root operations protocol directly.
extension OnboardServiceClient: OnboardingRootServicing {}
