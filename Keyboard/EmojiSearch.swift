import Foundation

/// Finds emoji by name or keyword, in the keyboard's current language and in English.
/// Data: Keyboard/EmojiSearch/emoji-search-<lang>.json, made from Unicode CLDR annotations
/// (each emoji → "name|keyword|keyword…", already lower-cased and without accents).
/// Only the files for the language in use are loaded, and they're freed on a memory warning.
final class EmojiSearch {
    static let shared = EmojiSearch()

    private struct Entry { let emoji: String; let words: [String] }
    private var indexes: [String: [Entry]] = [:]
    /// Each emoji's place in the emoji panel (earlier = more common). Read from emoji.json itself,
    /// so it's safe from any thread.
    private var orderCache: [String: Int]?
    private let orderLock = NSLock()
    private var order: [String: Int] {
        orderLock.lock(); defer { orderLock.unlock() }
        if let orderCache { return orderCache }
        var o: [String: Int] = [:]
        if let url = Bundle.main.url(forResource: "emoji", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let groups = try? JSONDecoder().decode([EmojiGroup].self, from: data) {
            for (i, e) in groups.flatMap(\.emojis).enumerated() where o[e] == nil { o[e] = i }
        }
        orderCache = o
        return o
    }

    /// Search runs on the main thread, emoji suggestions on the predictor's queue: one lock for the cache.
    private let lock = NSLock()

    func purge() { lock.lock(); indexes = [:]; lock.unlock() }

    /// One emoji for the suggestion bar: the best emoji whose name or a keyword is exactly this word
    /// (in the keyboard's language or English), like the iPhone's emoji predictions. nil if none.
    func suggestion(for word: String, language: String) -> String? {
        let w = Self.normalize(word)
        guard w.count >= 2, !w.contains(" ") else { return nil }
        var best: (emoji: String, score: Int)?
        let order = self.order
        for lang in Set([language, "en"]) {
            for entry in index(for: lang) {
                var score: Int?
                if entry.words.first == w { score = 0 }                                   // its name
                else if entry.words.dropFirst().contains(w) { score = 1 }                // a keyword
                guard let score else { continue }
                let rank = score * 10_000 + (order[entry.emoji] ?? 9_999)
                if rank < best?.score ?? .max { best = (entry.emoji, rank) }
            }
        }
        return best?.emoji
    }

    /// Up to `limit` emoji whose name or keywords start with every word typed, best first.
    func search(_ query: String, language: String, limit: Int = 80) -> [String] {
        let tokens = Self.normalize(query).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return [] }
        var best: [String: Int] = [:]           // emoji → score (lower is better)
        for lang in Set([language, "en"]) {
            for entry in index(for: lang) {
                guard let score = Self.score(entry.words, tokens) else { continue }
                if score < best[entry.emoji] ?? .max { best[entry.emoji] = score }
            }
        }
        let order = self.order
        return best.sorted {
            $0.value != $1.value ? $0.value < $1.value : (order[$0.key] ?? .max) < (order[$1.key] ?? .max)
        }
        .prefix(limit).map(\.key)
    }

    /// 0: the name starts with the query · 1: a keyword starts with it · 2: every word matches
    /// the start of some word · nil: no match.
    private static func score(_ words: [String], _ tokens: [String]) -> Int? {
        let query = tokens.joined(separator: " ")
        if let name = words.first, name.hasPrefix(query) { return 0 }
        if words.contains(where: { $0.hasPrefix(query) }) { return 1 }
        let parts = words.flatMap { $0.split(separator: " ") }
        for t in tokens where !parts.contains(where: { $0.hasPrefix(t) }) { return nil }
        return 2
    }

    private func index(for lang: String) -> [Entry] {
        lock.lock(); defer { lock.unlock() }
        if let cached = indexes[lang] { return cached }
        guard let url = Bundle.main.url(forResource: "emoji-search-\(lang)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode([String: String].self, from: data) else {
            indexes[lang] = []
            return []
        }
        let list = map.map { Entry(emoji: $0.key, words: $0.value.components(separatedBy: "|")) }
        indexes[lang] = list
        return list
    }

    /// Same folding as the data files: lower case, no accents or harakat, one Arabic alef/yeh/heh form.
    static func normalize(_ s: String) -> String {
        var t = s.lowercased().folding(options: [.diacriticInsensitive], locale: nil)
        for (a, b) in [("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ٱ", "ا"), ("ى", "ي"), ("ئ", "ي"),
                       ("ؤ", "و"), ("ة", "ه"), ("ـ", "")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        t.unicodeScalars.removeAll { $0.properties.generalCategory == .nonspacingMark }
        return t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// Skin tones: which emoji have them, and the tone the user last picked for each.
enum EmojiTones {
    /// The five Fitzpatrick modifiers, light → dark.
    static let modifiers = ["\u{1F3FB}", "\u{1F3FC}", "\u{1F3FD}", "\u{1F3FE}", "\u{1F3FF}"]
    private static let savedKey = "emojiTones.v1"

    /// Emoji that support tones (Keyboard/emoji-tones.json, from unicode-emoji-json, MIT).
    private static var supported: Set<String> = {
        guard let url = Bundle.main.url(forResource: "emoji-tones", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(list.map(key))
    }()

    private static var saved: [String: String] = {
        (UserDefaults.standard.dictionary(forKey: savedKey) as? [String: String]) ?? [:]
    }()

    /// Lookup key: the emoji without variation selectors or tones.
    static func key(_ e: String) -> String {
        var scalars = e.unicodeScalars
        scalars.removeAll { $0.value == 0xFE0F || (0x1F3FB...0x1F3FF).contains($0.value) }
        return String(scalars)
    }

    static func hasTone(_ e: String) -> Bool { e.unicodeScalars.contains { (0x1F3FB...0x1F3FF).contains($0.value) } }

    static func supportsTones(_ e: String) -> Bool { supported.contains(key(e)) }

    /// The six choices for the long-press strip: default yellow, then light → dark.
    static func variants(of e: String) -> [String] {
        var scalars = e.unicodeScalars
        scalars.removeAll { (0x1F3FB...0x1F3FF).contains($0.value) }
        let base = String(scalars)
        return [base] + modifiers.map { apply($0, to: base) }
    }

    /// How the emoji shows in the grid: with the tone the user picked last time, if any.
    static func display(_ e: String) -> String {
        guard !hasTone(e), let tone = saved[key(e)], supportsTones(e) else { return e }
        return apply(tone, to: e)
    }

    /// Remembers the tone of a chosen variant (or the plain yellow one) for next time.
    static func remember(_ variant: String) {
        let k = key(variant)
        if let tone = variant.unicodeScalars.first(where: { (0x1F3FB...0x1F3FF).contains($0.value) }) {
            saved[k] = String(tone)
        } else {
            saved[k] = nil
        }
        UserDefaults.standard.set(saved, forKey: savedKey)
    }

    /// Puts the tone after every person/hand in the emoji (so 🧑‍🤝‍🧑 gets it on both people),
    /// dropping the variation selector that followed them.
    static func apply(_ tone: String, to e: String) -> String {
        guard let toneScalar = tone.unicodeScalars.first else { return e }
        var out = String.UnicodeScalarView()
        var lastWasBase = false
        for s in e.unicodeScalars {
            if s.value == 0xFE0F && lastWasBase { lastWasBase = false; continue }
            out.append(s)
            lastWasBase = s.properties.isEmojiModifierBase
            if lastWasBase { out.append(toneScalar) }
        }
        return String(out)
    }
}
