import Foundation

/// Explicit representation of whether displayed data came from a live sync or local offline cache.
enum DataFreshness: Equatable, Sendable {
    case neverSynced
    case fresh(Date)
    case cached(Date)
    case stale(Date)

    var lastSyncedAt: Date? {
        switch self {
        case .neverSynced:
            return nil
        case .fresh(let date), .cached(let date), .stale(let date):
            return date
        }
    }

    var isCached: Bool {
        switch self {
        case .cached, .stale:
            return true
        case .fresh, .neverSynced:
            return false
        }
    }
}

/// Tracks synchronization timestamps, cache state, and non-destructive error messages per data source.
struct SyncStatus: Equatable, Sendable {
    var freshness: DataFreshness = .neverSynced
    var isSyncing: Bool = false
    var lastError: String?

    var lastSyncedAt: Date? {
        freshness.lastSyncedAt
    }

    static func evaluateFreshness(syncedAt: Date?, isFromCache: Bool, now: Date = Date(), staleInterval: TimeInterval = 60 * 60 * 6) -> DataFreshness {
        guard let syncedAt else { return .neverSynced }
        if !isFromCache {
            return .fresh(syncedAt)
        }
        if now.timeIntervalSince(syncedAt) > staleInterval {
            return .stale(syncedAt)
        }
        return .cached(syncedAt)
    }
}

/// Versioned envelope written to on-device cache files so sync timestamps survive app restarts.
struct CachedEnvelope<T: Codable>: Codable {
    let schemaVersion: Int
    let syncedAt: Date
    let payload: T

    init(payload: T, syncedAt: Date = Date(), schemaVersion: Int = 1) {
        self.schemaVersion = schemaVersion
        self.syncedAt = syncedAt
        self.payload = payload
    }
}
