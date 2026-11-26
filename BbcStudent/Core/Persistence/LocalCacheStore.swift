import Foundation

/// Shared on-device cache and preference storage keys across foreground app state and background refresh.
enum AppCacheKey {
    static let extranetSnapshot = "extranet_snapshot_v1"
    static let moodleSnapshot = "moodle_snapshot_v1"
    static let icsEvents = "ics_events_v1"
    static let tamEvents = "tam_stundenplan_events_v1"
    static let tamImportedGrades = "tam_imported_grades_v1"
    static let outlookFeedEvents = "outlook_feed_events_v1"
    static let sbbConnections = "sbb_connections_v1"
    static let homeWeather = "home_weather_v1"
    static let workplaceWeather = "workplace_weather_v1"
    static let preferencesDefaultsKey = "ch.bbcag.student.displayPreferences.v1"
}

/// On-device JSON file cache storing snapshots under Application Support with iOS data protection.
final class LocalCacheStore: @unchecked Sendable {
    private let directoryURL: URL
    private let fileManager: FileManager
    private let lock = NSLock()

    init(directoryURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.directoryURL = base.appendingPathComponent("BbcStudentCache", isDirectory: true)
        }
    }

    func save<T: Codable>(_ value: T, key: String, syncedAt: Date = Date()) throws {
        lock.lock()
        defer { lock.unlock() }

        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let envelope = CachedEnvelope(payload: value, syncedAt: syncedAt)
        let data = try encoder.encode(envelope)
        let fileURL = fileURL(for: key)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load<T: Codable>(_ type: T.Type, for key: String) -> CachedEnvelope<T>? {
        lock.lock()
        defer { lock.unlock() }

        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        if type == ExtranetDashboardSnapshot.self {
            decoder.userInfo[.extranetWeightTicks] = true
        }
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(CachedEnvelope<T>.self, from: data)
    }

    func remove(key: String) {
        lock.lock()
        defer { lock.unlock() }

        let url = fileURL(for: key)
        try? fileManager.removeItem(at: url)
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }

        guard fileManager.fileExists(atPath: directoryURL.path) else { return }
        if let contents = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) {
            for item in contents {
                try? fileManager.removeItem(at: item)
            }
        }
    }

    func totalByteCount() -> Int64 {
        lock.lock()
        defer { lock.unlock() }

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
        let sanitized = key.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        let safeKey = (sanitized.isEmpty || sanitized == "." || sanitized == "..") ? "cache" : sanitized
        return directoryURL.appendingPathComponent("\(safeKey).json")
    }
}
