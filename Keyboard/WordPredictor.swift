import UIKit

/// Word suggestions learned from what the user types.
///
/// * Counts every word the user finishes (per language) and which word followed which,
///   so it can complete a word ("pla" → "planning") and guess the next one ("work" → "order").
/// * Falls back to iOS's own dictionary (UITextChecker) when history has too few matches.
/// * Stored only on this device, in the keyboard's own container. "Clear typing history"
///   in the app sets a date in the shared settings; anything learned before it is wiped.
/// Not thread-safe by itself: the keyboard calls it only from one serial background queue.
final class WordPredictor {
    private struct Store: Codable {
        var words: [String: [String: Int]] = [:]              // language → word → count
        var next: [String: [String: [String: Int]]] = [:]     // language → previous → next → count
        var createdAt = Date()
    }

    private var store = Store()
    private var dirty = false
    private let checker = UITextChecker()
    private let maxWordsPerLanguage = 8000
    private lazy var checkerLanguages = Set(UITextChecker.availableLanguages)

    private let url: URL? = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        if let dir { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        return dir?.appendingPathComponent("word-history.json")
    }()

    /// One language's common words (from wordfreq; see README), loaded only when that
    /// language is used. `byRank` is most-frequent first; `sorted` is for fast prefix search.
    private struct CommonWords {
        let byRank: [String]
        let sorted: [(word: String, rank: Int)]
    }
    private var commonCache: [String: CommonWords] = [:]

    private func common(_ lang: String) -> CommonWords {
        if let cached = commonCache[lang] { return cached }
        var words: [String] = []
        if let url = Bundle.main.url(forResource: "words-\(lang)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([String].self, from: data) {
            words = list
        }
        let sorted = words.enumerated().map { (word: $0.element.lowercased(), rank: $0.offset) }
            .sorted { $0.word < $1.word }
        let entry = CommonWords(byRank: words, sorted: sorted)
        if commonCache.count >= 2 { commonCache.removeAll() }    // keep at most the last two languages
        commonCache[lang] = entry
        return entry
    }

    /// Common words starting with `prefix` (lower-cased), most frequent first.
    private func commonMatches(_ prefix: String, in c: CommonWords, limit: Int) -> [String] {
        var lo = 0, hi = c.sorted.count                       // binary search for the first match
        while lo < hi {
            let mid = (lo + hi) / 2
            if c.sorted[mid].word < prefix { lo = mid + 1 } else { hi = mid }
        }
        var hits: [(String, Int)] = []
        var i = lo
        while i < c.sorted.count, c.sorted[i].word.hasPrefix(prefix) {
            if c.sorted[i].word != prefix { hits.append((c.byRank[c.sorted[i].rank], c.sorted[i].rank)) }
            i += 1
        }
        return hits.sorted { $0.1 < $1.1 }.prefix(limit).map { $0.0 }
    }

    /// Frees memory (called on a memory warning).
    func purgeCaches() { commonCache.removeAll() }

    init() {
        if let url, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode(Store.self, from: data) {
            store = saved
        }
    }

    // MARK: Learning

    func learn(_ word: String, after previous: String?, language: KeyboardLanguage) {
        let w = normalize(word)
        guard w.count >= 2, w.count <= 40, !w.allSatisfy(\.isNumber) else { return }
        let lang = language.rawValue
        store.words[lang, default: [:]][w, default: 0] += 1
        if let p = previous.map(normalize), p.count >= 1 {
            store.next[lang, default: [:]][p, default: [:]][w, default: 0] += 1
        }
        if (store.words[lang]?.count ?? 0) > maxWordsPerLanguage { prune(lang) }
        dirty = true
    }

    func clear() {
        store = Store()
        dirty = true
        save()
    }

    /// Wipes history learned before the app's "Clear typing history" date.
    func applyClear(since date: Date) {
        if date > store.createdAt { clear() }
    }

    func save() {
        guard dirty, let url, let data = try? JSONEncoder().encode(store) else { return }
        try? data.write(to: url, options: .atomic)
        dirty = false
    }

    // MARK: Suggesting

    /// Three suggestions for the word being typed (`prefix`), or for the next word when empty.
    /// Order: your own history (with a boost for words that usually follow the previous one),
    /// then the language's most common words, then iOS's dictionary.
    func suggestions(prefix: String, previous: String?, language: KeyboardLanguage, limit: Int = 3) -> [String] {
        let lang = language.rawValue
        let words = store.words[lang] ?? [:]
        let followers = previous.flatMap { store.next[lang]?[normalize($0)] } ?? [:]
        let commonWords = common(lang)
        var result: [String] = []
        let prev = previous.map(normalize)
        func add(_ w: String) {
            guard result.count < limit, !result.contains(where: { normalize($0) == normalize(w) }) else { return }
            if prefix.isEmpty && normalize(w) == prev { return }   // don't suggest "the the"
            result.append(w)
        }

        if prefix.isEmpty {
            // Next word: what usually follows, then your most used words, then the most common words.
            followers.sorted { $0.value > $1.value }.forEach { add($0.key) }
            words.sorted { $0.value > $1.value }.prefix(limit).forEach { add($0.key) }
            commonWords.byRank.prefix(10).forEach { add($0) }
            return result
        }

        let p = normalize(prefix)
        let scored = words.compactMap { (w, count) -> (String, Int)? in
            guard w.hasPrefix(p), w != p else { return nil }
            return (w, count + 5 * (followers[w] ?? 0))
        }
        scored.sorted { $0.1 > $1.1 }.forEach { add($0.0) }

        if result.count < limit {
            commonMatches(p, in: commonWords, limit: limit).forEach { add($0) }
        }
        if result.count < limit, let code = language.checkerCode, checkerLanguages.contains(code) {
            let range = NSRange(location: 0, length: (prefix as NSString).length)
            for c in checker.completions(forPartialWordRange: range, in: prefix, language: code) ?? [] {
                if normalize(c) != p { add(normalize(c)) }
            }
        }
        // Still short (rare): offer what was typed, as typed.
        if result.isEmpty { result = [prefix] }
        return result.map { matchCase(of: prefix, $0, language: language) }
    }

    // MARK: Helpers

    private func normalize(_ s: String) -> String { s.lowercased() }

    private func matchCase(of prefix: String, _ word: String, language: KeyboardLanguage) -> String {
        guard let first = prefix.first, String(first) != String(first).lowercased() else { return word }
        if prefix.count > 1 && prefix == language.uppercased(prefix) { return language.uppercased(word) }
        return language.uppercased(String(word.prefix(1))) + word.dropFirst()
    }

    private func prune(_ lang: String) {
        guard var words = store.words[lang] else { return }
        let keep = words.sorted { $0.value > $1.value }.prefix(maxWordsPerLanguage * 3 / 4)
        words = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        store.words[lang] = words
        store.next[lang] = store.next[lang]?.filter { words[$0.key] != nil }
    }
}

/// Finds the word being typed and the word before it, from the text before the cursor.
enum WordContext {
    static func isWordCharacter(_ c: Character) -> Bool {
        if c.isLetter || c == "'" || c == "’" { return true }
        guard let s = c.unicodeScalars.first else { return false }
        switch s.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true   // harakat, matras
        default: return false
        }
    }

    static func split(_ before: String) -> (partial: String, previous: String?) {
        let chars = Array(before)
        var i = chars.count
        while i > 0, isWordCharacter(chars[i - 1]) { i -= 1 }
        let partial = String(chars[i...])
        var j = i
        while j > 0, chars[j - 1] == " " { j -= 1 }
        var k = j
        while k > 0, isWordCharacter(chars[k - 1]) { k -= 1 }
        let previous = k < j ? String(chars[k..<j]) : nil
        return (partial, previous)
    }
}
