import Foundation

/// One clipboard entry. `pinned` = saved for future use (never expires).
struct ClipItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var date: Date = Date()
    var pinned: Bool = false
}

/// Clipboard history shared by the keyboard and the app.
///
/// Like settings, it is kept in the App Group (shared with the app when the keyboard
/// has Full Access) and in local defaults; the newest copy wins on load.
enum ClipboardStore {
    private static let key = "clipboard.v1"
    /// Fixed rule shown in the app: recent clips last 1 day (20 at most); pinned clips stay (50 at most).
    private static let maxRecent = 20
    private static let maxPinned = 50
    private static let recentLifetime: TimeInterval = 86_400
    /// Longest text kept as a clip (characters).
    static let maxClipLength = 5000

    private struct File: Codable { var items: [ClipItem]; var updatedAt: Date }
    private static var group: UserDefaults? { UserDefaults(suiteName: SettingsStore.appGroupID) }

    static func load(retention: ClipRetention) -> [ClipItem] {
        let files: [File] = [group, UserDefaults.standard]
            .compactMap { $0?.data(forKey: key) }
            .compactMap { try? JSONDecoder().decode(File.self, from: $0) }
        let items = files.max(by: { $0.updatedAt < $1.updatedAt })?.items ?? []
        return prune(items, retention: retention)
    }

    @discardableResult
    static func save(_ items: [ClipItem]) -> [ClipItem] {
        let file = File(items: items, updatedAt: Date())
        if let data = try? JSONEncoder().encode(file) {
            group?.set(data, forKey: key)
            UserDefaults.standard.set(data, forKey: key)
        }
        return items
    }

    /// Adds text at the top (or moves an existing identical entry there).
    @discardableResult
    static func add(_ text: String, pinned: Bool = false, retention: ClipRetention) -> [ClipItem] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return load(retention: retention) }
        var items = load(retention: retention)
        let wasPinned = items.first(where: { $0.text == text })?.pinned ?? false
        items.removeAll { $0.text == text }
        items.insert(ClipItem(text: text, pinned: pinned || wasPinned), at: 0)
        return save(prune(items, retention: retention))
    }

    static func setPinned(_ id: UUID, _ pinned: Bool, retention: ClipRetention) -> [ClipItem] {
        var items = load(retention: retention)
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].pinned = pinned; items[i].date = Date() }
        return save(items)
    }

    static func delete(_ id: UUID, retention: ClipRetention) -> [ClipItem] {
        var items = load(retention: retention)
        items.removeAll { $0.id == id }
        return save(items)
    }

    static func clearRecent(retention: ClipRetention) -> [ClipItem] {
        save(load(retention: retention).filter(\.pinned))
    }

    /// Drops recent clips older than a day and keeps at most 20 recent and 50 pinned ones.
    /// (`retention` is no longer a choice in the app; it stays in the signature for older callers.)
    static func prune(_ items: [ClipItem], retention: ClipRetention) -> [ClipItem] {
        let now = Date()
        var recentCount = 0, pinnedCount = 0
        return items.filter { item in
            if item.pinned { pinnedCount += 1; return pinnedCount <= maxPinned }
            if now.timeIntervalSince(item.date) > recentLifetime { return false }
            recentCount += 1
            return recentCount <= maxRecent
        }
    }
}
