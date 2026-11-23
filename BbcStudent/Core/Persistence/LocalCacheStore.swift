import Foundation

/// On-device JSON file cache storing snapshots under Application Support with iOS data protection.
final class LocalCacheStore: @unchecked Sendable {
    private let directoryURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(directoryURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.directoryURL = base.appendingPathComponent("BbcStudentCache", isDirectory: true)
        }

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    func save<T: Codable>(_ value: T, key: String, syncedAt: Date = Date()) throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let envelope = CachedEnvelope(payload: value, syncedAt: syncedAt)
        let data = try encoder.encode(envelope)
        let fileURL = fileURL(for: key)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load<T: Codable>(_ type: T.Type, for key: String) -> CachedEnvelope<T>? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(CachedEnvelope<T>.self, from: data)
    }

    func remove(key: String) {
        let url = fileURL(for: key)
        try? fileManager.removeItem(at: url)
    }

    func clearAll() {
        guard fileManager.fileExists(atPath: directoryURL.path) else { return }
        if let contents = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) {
            for item in contents {
                try? fileManager.removeItem(at: item)
            }
        }
    }

    func totalByteCount() -> Int64 {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }

        return contents.reduce(0) { partial, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return partial + Int64(size)
        }
    }

    private func fileURL(for key: String) -> URL {
        let safeKey = key.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        return directoryURL.appendingPathComponent("\(safeKey).json")
    }
}
