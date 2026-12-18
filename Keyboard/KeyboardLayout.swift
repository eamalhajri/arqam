import CoreGraphics
import Foundation

enum KeyStyle { case normal, special }

/// What happens when a long-press popup option is chosen.
enum PopupCommand: Equatable {
    case insert(String)
    case digit(NumeralSystem, Int)
    case panel(KeyboardPanel)
    case toggleNumberRow
    case numberPad
    case openApp
}

struct PopupOption: Equatable {
    let label: String
    var caption: String? = nil
    var systemImage: String? = nil
    let command: PopupCommand
}

/// One key, with its frame in the keyboard's own coordinates.
struct KeySpec: Identifiable, Equatable {
    enum Kind: Equatable {
        case character(String)
        case digit(Int)
        case shift, backspace, space, returnKey, symbols, symbolPage, emoji, globe, punctuation, diacritics
        case padToggle, padClose
    }
    let id: String
    let kind: Kind
    var label: String = ""
    var systemImage: String? = nil
    var caption: String? = nil          // small text under the label (space bar)
    let frame: CGRect
    var style: KeyStyle = .normal
    var fontScale: CGFloat = 1
    var on: Bool = false                // shift engaged
    /// Long-press choices (first = what a plain tap types).
    var alternates: [PopupOption] = []
    /// Show the popup as soon as the key is touched (diacritics key).
    var popupOnTouch = false

    /// Letters and digits pop up above the finger when pressed (key press effect "Pop-up").
    var showsCallout: Bool {
        switch kind {
        case .character, .digit: return !label.isEmpty
        default: return false
        }
    }
}

struct KeyboardMetrics: Equatable {
    let keyHeight: CGFloat
    let spacing: CGFloat
    let fontSize: CGFloat
    var edge: CGFloat { spacing / 2 }   // rows run almost to the screen edge

    /// - screenHeight: the screen's long side in points (667 iPhone SE … 956 Pro Max).
    /// - autoSize: fit the keys to the screen (default). Off: use `size` instead.
    init(isPad: Bool, compactHeight: Bool, screenHeight: CGFloat = 844,
         autoSize: Bool = true, size: KeyboardSize = .normal) {
        // Reference sizes (iPhone 15/16 portrait = 47 pt keys).
        let base: (h: CGFloat, s: CGFloat, f: CGFloat)
        if isPad {
            base = (58, 8, 24)
        } else if compactHeight {   // iPhone landscape
            base = (32, 5, 18)
        } else {
            base = (47, 7, 23)
        }
        let scale: CGFloat
        if autoSize {
            // iPhone portrait: keys grow with the screen so the keyboard stays ~37% of its height
            // (SE ≈ 40 pt, 15/16 ≈ 47 pt, Pro Max ≈ 50 pt). Landscape and iPad keep their sizes.
            scale = (isPad || compactHeight) ? 1 : min(max(screenHeight * 0.0557, 40), 50) / base.h
        } else {
            scale = size.scale
        }
        keyHeight = (base.h * scale).rounded()
        spacing = max(4, (base.s * scale).rounded())
        fontSize = (base.f * scale).rounded()
    }
}

/// Builds the key frames for the current state. Used for drawing and for hit-testing.
enum KeyboardLayout {

    struct Result { let keys: [KeySpec]; let bar: CGRect? }

    static func barHeight(_ m: KeyboardMetrics) -> CGFloat { (m.keyHeight * 0.85).rounded() }

    static func build(for state: KeyboardState, width W: CGFloat, m: KeyboardMetrics) -> Result {
        var keys: [KeySpec] = []
        let s = m.spacing, e = m.edge, h = m.keyHeight
        if let mode = state.padMode {
            return Result(keys: padKeys(state: state, mode: mode, width: W, m: m), bar: nil)
        }
        var y = s
        var bar: CGRect? = nil
        // Suggestion bar: always the top row, above the numbers.
        if state.showsBar {
            // While searching emoji the top area has two rows: results, then the search field.
            let barH = topHeight(state, m)
            bar = CGRect(x: 0, y: 0, width: W, height: barH)
            y = barH + s / 2
        }
        let lang = state.language
        let settings = state.settings

        // Width of a key in a 10-key row that fills the screen edge to edge.
        let base = (W - 2 * e - 9 * s) / 10

        // Number row: 10 keys, edge to edge.
        if state.numberRowShown {
            let systems = settings.variantSystems(for: lang)
            for (i, digit) in state.digits.enumerated() {
                let frame = CGRect(x: e + CGFloat(i) * (base + s), y: y, width: base, height: h)
                let alts = systems.map { PopupOption(label: $0.digits[i], command: .digit($0, i)) }
                keys.append(KeySpec(id: "d\(i)", kind: .digit(i), label: digit, frame: frame,
                                    alternates: alts.count > 1 ? alts : []))
            }
            y += h + s
        }

        // Letter rows: one key width for all letter rows (set by the longest row),
        // each row fills to the edges; on the last row shift/delete take the spare width.
        let rows = state.mainRows
        let maxLetters = max(10, rows.map(\.count).max() ?? 10)
        let unit = (W - 2 * e - CGFloat(maxLetters - 1) * s) / CGFloat(maxLetters)

        for (r, row) in rows.enumerated() {
            let isLast = r == rows.count - 1
            let hasShift = isLast && !state.showingSymbols && lang.hasShift
            let hasPageKey = isLast && state.showingSymbols
            let hasLeftKey = hasShift || hasPageKey
            let lettersW = CGFloat(row.count) * unit + CGFloat(max(row.count - 1, 0)) * s
            var x: CGFloat

            if isLast {
                let spare = W - 2 * e - lettersW - s * CGFloat(hasLeftKey ? 2 : 1)
                // With shift (or 1/2) on the left, both side keys share the spare width. Without one
                // (Arabic…), the letters start at the left edge, each under a key of the row above,
                // and delete (as wide as Return) sits at the right edge with any gap before it.
                let sideW = hasLeftKey ? spare / 2 : min(spare, base * 1.6)
                x = e
                // Right-to-left languages (Arabic, Persian, Urdu) line up from the right: the letters
                // end right next to delete, and any spare space goes to the left edge instead.
                if !hasLeftKey && lang.isRightToLeft {
                    x = W - e - sideW - s - lettersW
                }
                if hasShift {
                    keys.append(KeySpec(id: "shift", kind: .shift,
                                        systemImage: state.shift == .locked ? "capslock.fill"
                                                   : (state.shift == .on ? "shift.fill" : "shift"),
                                        frame: CGRect(x: x, y: y, width: sideW, height: h),
                                        style: state.shift == .off ? .special : .normal,
                                        on: state.shift != .off))
                    x += sideW + s
                }
                if hasPageKey {
                    keys.append(KeySpec(id: "page", kind: .symbolPage, label: "\(state.symbolPage)/2",
                                        frame: CGRect(x: x, y: y, width: sideW, height: h),
                                        style: .special, fontScale: 0.7))
                    x += sideW + s
                }
                for (i, ch) in row.enumerated() {
                    keys.append(letterKey(ch, id: "r\(r)k\(i)", x: x, y: y, w: unit, h: h, lang: lang))
                    x += unit + s
                }
                keys.append(KeySpec(id: "del", kind: .backspace, systemImage: "delete.left",
                                    // Always at the right edge; without shift it's as wide as Return.
                                    frame: hasLeftKey ? CGRect(x: x, y: y, width: W - e - x, height: h)
                                                      : CGRect(x: W - e - sideW, y: y, width: sideW, height: h),
                                    style: .special))
            } else {
                x = (W - lettersW) / 2           // shorter rows are centred
                for (i, ch) in row.enumerated() {
                    keys.append(letterKey(ch, id: "r\(r)k\(i)", x: x, y: y, w: unit, h: h, lang: lang))
                    x += unit + s
                }
            }
            y += h + s
        }

        // Bottom row: symbols · emoji · (globe) · space · (diacritics) · punctuation · return
        var widths: [(KeySpec.Kind, CGFloat)] = [(.symbols, base * 1.25), (.emoji, base * 1.1)]
        if state.needsGlobeKey { widths.append((.globe, base * 1.1)) }
        widths.append((.space, 0))
        if lang.hasDiacritics && !state.showingSymbols { widths.append((.diacritics, base)) }
        widths.append((.punctuation, base))
        widths.append((.returnKey, base * 1.6))
        let fixed = widths.reduce(0) { $0 + $1.1 }
        let spaceW = W - 2 * e - fixed - s * CGFloat(widths.count - 1)
        var x = e
        for (kind, w0) in widths {
            let w = kind == .space ? spaceW : w0
            let frame = CGRect(x: x, y: y, width: w, height: h)
            keys.append(bottomKey(kind, frame: frame, state: state))
            x += w + s
        }
        return Result(keys: keys, bar: bar)
    }

    /// Height of the top area: the suggestion bar, or while searching emoji the results row plus the
    /// search field, which use the number row's space so the keyboard doesn't change height.
    static func topHeight(_ state: KeyboardState, _ m: KeyboardMetrics) -> CGFloat {
        guard state.isSearchingEmoji else { return barHeight(m) }
        return state.settings.showNumberRow ? barHeight(m) + m.keyHeight + m.spacing : barHeight(m) * 2
    }

    static func height(for state: KeyboardState, m: KeyboardMetrics) -> CGFloat {
        let rows = CGFloat(max(state.visibleRowCount, 4))
        let bar = state.showsBar ? topHeight(state, m) - m.spacing / 2 : 0
        return rows * m.keyHeight + (rows + 1) * m.spacing + bar
    }

    /// Combining marks (Hindi matras, harakat) are shown on a dotted circle so they're visible.
    static func displayLabel(_ ch: String) -> String {
        guard let first = ch.unicodeScalars.first else { return ch }
        switch first.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return "\u{25CC}" + ch
        default: return ch
        }
    }

    private static func letterKey(_ ch: String, id: String, x: CGFloat, y: CGFloat,
                                  w: CGFloat, h: CGFloat, lang: KeyboardLanguage) -> KeySpec {
        let alts = lang.alternates(for: ch).map { PopupOption(label: displayLabel($0), command: .insert($0)) }
        return KeySpec(id: id, kind: .character(ch), label: displayLabel(ch),
                       frame: CGRect(x: x, y: y, width: w, height: h), alternates: alts)
    }

    private static func bottomKey(_ kind: KeySpec.Kind, frame: CGRect, state: KeyboardState) -> KeySpec {
        let lang = state.language
        switch kind {
        case .symbols:
            let label = state.showingSymbols ? lang.lettersLabel : state.rowSystem.keyLabel
            return KeySpec(id: "sym", kind: .symbols, label: label, frame: frame, style: .special, fontScale: 0.7)
        case .emoji:
            // Long-press: one choice, Settings, which opens the Arqam app.
            let menu = [PopupOption(label: loc("Settings"), systemImage: "gearshape", command: .openApp)]
            return KeySpec(id: "emoji", kind: .emoji, systemImage: "face.smiling", caption: "•••",
                           frame: frame, style: .special, alternates: menu)
        case .globe:
            return KeySpec(id: "globe", kind: .globe, systemImage: "globe", frame: frame, style: .special)
        case .space:
            let langs = state.settings.enabledLanguages
            // Up to 4 languages: "‹ AR EN FR ›"; more: just the neighbours either side.
            let caption: String?
            if langs.count <= 1 {
                caption = nil
            } else if langs.count <= 4 {
                caption = "‹  " + langs.map(\.code).joined(separator: " ") + "  ›"
            } else {
                let i = langs.firstIndex(of: lang) ?? 0
                let prev = langs[(i + langs.count - 1) % langs.count].code
                let next = langs[(i + 1) % langs.count].code
                caption = "‹ \(prev)   \(next) ›"
            }
            return KeySpec(id: "space", kind: .space, label: lang.displayName, caption: caption,
                           frame: frame, fontScale: 0.6)
        case .diacritics:
            let opts = KeyboardLanguage.arabicDiacritics.map { PopupOption(label: "\u{25CC}" + $0, command: .insert($0)) }
            return KeySpec(id: "harakat", kind: .diacritics, label: "\u{25CC}\u{064B}", frame: frame,
                           style: .special, alternates: opts, popupOnTouch: true)
        case .punctuation:
            let p = lang.punctuation
            let label = p.prefix(3).joined()
            return KeySpec(id: "punct", kind: .punctuation, label: label, frame: frame, style: .special,
                           fontScale: 0.75, alternates: p.map { PopupOption(label: $0, command: .insert($0)) })
        case .returnKey:
            return KeySpec(id: "ret", kind: .returnKey, systemImage: "return", frame: frame, style: .special)
        default:
            return KeySpec(id: "?", kind: kind, frame: frame)
        }
    }

    // MARK: Number pad

    /// 3×4 digit grid in the chosen number type, with a narrower column on the right:
    ///   1 2 3 ⌫ / 4 5 6 ⇄ / 7 8 9 ABC / sep 0 ␣ ⏎
    private static func padKeys(state: KeyboardState, mode: PadMode, width W: CGFloat, m: KeyboardMetrics) -> [KeySpec] {
        let s = m.spacing, e = m.edge
        let H = height(for: state, m: m)
        let keyH = (H - 5 * s) / 4
        let digitW = (W - 2 * e - 3 * s) * 0.27
        let sideW = W - 2 * e - 3 * s - 3 * digitW
        let digits = state.padDigits
        let western = NumeralSystem.western.digits
        let showWestern = !state.padWestern && state.rowSystem != .western
        let others = state.settings.variantSystems(for: state.language)
        var keys: [KeySpec] = []

        func frame(_ col: Int, _ row: Int) -> CGRect {
            CGRect(x: e + CGFloat(col) * (digitW + s), y: s + CGFloat(row) * (keyH + s),
                   width: col == 3 ? sideW : digitW, height: keyH)
        }
        func digitKey(_ value: Int, col: Int, row: Int) {
            let i = (value + 9) % 10                       // digits[] is 1…9, 0
            let d = digits[i]
            let alts = others.count > 1 ? others.map { PopupOption(label: $0.digits[i], command: .insert($0.digits[i])) } : []
            keys.append(KeySpec(id: "p\(value)", kind: .character(d), label: d,
                                caption: showWestern ? western[i] : nil,
                                frame: frame(col, row), fontScale: d.count > 2 ? 0.8 : 1.15, alternates: alts))
        }
        for (n, (c, r)) in [(1, (0, 0)), (2, (1, 0)), (3, (2, 0)), (4, (0, 1)), (5, (1, 1)), (6, (2, 1)),
                            (7, (0, 2)), (8, (1, 2)), (9, (2, 2)), (0, (1, 3))] {
            digitKey(n, col: c, row: r)
        }

        // Bottom-left: the field's extra character, with the others on long-press.
        let arabicStyle = !state.padWestern && (state.rowSystem == .arabicIndic || state.rowSystem == .persian)
        let decimal = arabicStyle ? "٫" : "."
        let extra: String
        switch mode {
        case .phone: extra = "+"
        default:     extra = decimal
        }
        let extras = [extra] + ["+", "*", "#", ".", ",", "٫", "٬", "-", "%", "/"].filter { $0 != extra }
        keys.append(KeySpec(id: "pExtra", kind: .character(extra), label: extra, frame: frame(0, 3),
                            style: .special, alternates: extras.map { PopupOption(label: $0, command: .insert($0)) }))
        keys.append(KeySpec(id: "pSpace", kind: .space, systemImage: "space", frame: frame(2, 3), style: .special))

        // Right column
        keys.append(KeySpec(id: "del", kind: .backspace, systemImage: "delete.left", frame: frame(3, 0), style: .special))
        if state.rowSystem != .western {
            let current = state.padWestern ? NumeralSystem.western : state.rowSystem
            let other = state.padWestern ? state.rowSystem : NumeralSystem.western
            keys.append(KeySpec(id: "pToggle", kind: .padToggle, label: current.keyLabel,
                                caption: "⇄ " + other.keyLabel, frame: frame(3, 1), style: .special, fontScale: 0.7))
        } else {
            keys.append(KeySpec(id: "pMinus", kind: .character("-"), label: "-", frame: frame(3, 1), style: .special))
        }
        keys.append(KeySpec(id: "pClose", kind: .padClose, label: state.language.lettersLabel,
                            frame: frame(3, 2), style: .special, fontScale: 0.7))
        keys.append(KeySpec(id: "ret", kind: .returnKey, systemImage: "return", frame: frame(3, 3), style: .special))
        return keys
    }

    // MARK: Popup geometry (shared by drawing and touch tracking)

    /// Where a long-press popup sits. Options fill the bottom row first (closest to the finger),
    /// starting right above the pressed key; long lists use two rows. `reversed` means the rows
    /// grow leftwards from the key (keys on the right side), so the first option still sits above it.
    struct PopupGeometry {
        let origin: CGPoint
        let cell: CGSize
        let columns: Int
        let rows: Int
        let count: Int
        let reversed: Bool

        /// Frame of option `i`, relative to the popup's own top-left corner (padding 3).
        func cellFrame(_ i: Int) -> CGRect {
            let row = i / columns, col = i % columns
            let visualCol = reversed ? columns - 1 - col : col
            return CGRect(x: 3 + CGFloat(visualCol) * cell.width,
                          y: 3 + CGFloat(rows - 1 - row) * cell.height,
                          width: cell.width, height: cell.height)
        }

        var size: CGSize {
            CGSize(width: CGFloat(columns) * cell.width + 6, height: CGFloat(rows) * cell.height + 6)
        }
    }

    static func popupGeometry(for key: KeySpec, count: Int, width W: CGFloat, m: KeyboardMetrics) -> PopupGeometry {
        let base = (W - 2 * m.edge - 9 * m.spacing) / 10
        var cellH = m.keyHeight + 8
        // Long lists (e.g. punctuation) use up to 3 rows of at most 4–5, when there's room above
        // the key; short ones stay a single row.
        var rows = count > 5 ? (count > 10 ? 3 : 2) : 1
        while rows > 1 && key.frame.minY - CGFloat(rows) * cellH - 10 < 0 { rows -= 1 }
        let columns = Int((Double(count) / Double(rows)).rounded(.up))
        let cellW = min(max(base * 1.1, 42), (W - 2 * m.edge - 6) / CGFloat(columns))
        let total = cellW * CGFloat(columns) + 6
        // The first option sits right above the pressed key. Keys on the right grow leftwards.
        let preferredX = key.frame.midX - cellW / 2 - 3
        var reversed = key.frame.midX > W / 2 && (rows > 1 || preferredX + total > W - m.edge)
        var x = reversed ? max(m.edge, key.frame.midX + cellW / 2 + 3 - total)
                         : min(max(m.edge, preferredX), W - total - m.edge)
        // Always try to open ABOVE the finger, never under it.
        var y = key.frame.minY - CGFloat(rows) * cellH - 6 - 4
        if y < 0 {
            // Top row (the number row): use shorter cells that fit in the space above the key,
            // drawn over the suggestion bar while the finger is down.
            let room = key.frame.minY - 2 - 6
            if room >= 30 {
                cellH = room; y = 0
            } else {
                // No room above at all: open beside the finger on the same row.
                y = max(0, key.frame.minY - 4)
                if key.frame.midX < W / 2 {
                    reversed = false; x = min(key.frame.maxX + 4, W - total - m.edge)
                } else {
                    reversed = true; x = max(m.edge, key.frame.minX - 4 - total)
                }
            }
        }
        return PopupGeometry(origin: CGPoint(x: x, y: y), cell: CGSize(width: cellW, height: cellH),
                             columns: columns, rows: rows, count: count, reversed: reversed)
    }

    /// The bubble that shows a pressed letter above the finger (key press effect "Pop-up").
    /// nil when there's no room above the key (it is never drawn under the finger).
    static func calloutFrame(for key: KeySpec, width W: CGFloat, m: KeyboardMetrics) -> CGRect? {
        let w = max(key.frame.width * 1.3, key.frame.width + 10)
        let h = min(m.keyHeight + 6, key.frame.minY - 3)
        guard h >= 28 else { return nil }
        let x = min(max(0, key.frame.midX - w / 2), W - w)
        return CGRect(x: x, y: key.frame.minY - 3 - h, width: w, height: h)
    }

    /// The option under the finger: column from x, row from y (dragging up reaches the top row).
    static func popupIndex(at point: CGPoint, geometry g: PopupGeometry) -> Int {
        let rawCol = Int(((point.x - g.origin.x - 3) / g.cell.width).rounded(.down))
        let visualCol = min(max(rawCol, 0), g.columns - 1)
        let col = g.reversed ? g.columns - 1 - visualCol : visualCol
        let rowFromTop = Int(((point.y - g.origin.y - 3) / g.cell.height).rounded(.down))
        let row = g.rows - 1 - min(max(rowFromTop, 0), g.rows - 1)
        return min(row * g.columns + col, g.count - 1)
    }
}
