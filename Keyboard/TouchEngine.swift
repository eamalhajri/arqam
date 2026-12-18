import UIKit
import SwiftUI

/// Turns raw touches into key actions.
///
/// One transparent UIKit view covers the keys and tracks every finger separately
/// (multi-touch), which SwiftUI gestures can't do reliably. That gives:
/// * fast typing: a new finger commits the previous character immediately (rollover)
/// * long-press popups with slide-to-select (digits, letters, punctuation, emoji menu)
/// * delete auto-repeat
/// * swipe the space bar left/right to change language
final class TouchEngine {
    var keys: [KeySpec] = []
    var width: CGFloat = 0
    var metrics = KeyboardMetrics(isPad: false, compactHeight: false)

    private let state: KeyboardState
    private let perform: (KeyAction) -> Void

    private struct Tracked {
        let key: KeySpec
        let start: CGPoint
        var committed = false
        var swipe = false
        var slid = false
    }
    private var tracked: [ObjectIdentifier: Tracked] = [:]
    private var popupOwner: ObjectIdentifier?
    private var longPress: DispatchWorkItem?
    private var repeatTimer: Timer?
    private var lastShiftTap = Date.distantPast

    private let longPressDelay = 0.4
    private let swipeThreshold: CGFloat = 40

    init(state: KeyboardState, perform: @escaping (KeyAction) -> Void) {
        self.state = state
        self.perform = perform
    }

    // MARK: Hit testing

    private func key(at p: CGPoint) -> KeySpec? {
        let slop = metrics.spacing / 2 + 1
        if let k = keys.first(where: { $0.frame.insetBy(dx: -slop, dy: -slop).contains(p) }) { return k }
        // Between keys or at the edges: nearest key.
        return keys.min(by: { distance($0.frame, p) < distance($1.frame, p) })
    }

    private func distance(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }

    // MARK: Touch phases

    func began(_ id: ObjectIdentifier, at p: CGPoint) {
        guard state.touch.popup == nil, let k = key(at: p) else { return }

        // Rollover: a new finger commits any character still held by another finger.
        for (otherID, t) in tracked where !t.committed {
            if case .character = t.key.kind { commit(t.key); tracked[otherID]?.committed = true }
            if case .digit = t.key.kind { commit(t.key); tracked[otherID]?.committed = true }
        }

        tracked[id] = Tracked(key: k, start: p)
        state.touch.pressedKeys.insert(k.id)
        state.onKeyDown?(k.kind)

        switch k.kind {
        case .backspace:
            perform(.backspace)
            tracked[id]?.committed = true
            repeatTimer?.invalidate()
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                    self?.perform(.backspace)
                }
            }
        default:
            if k.popupOnTouch {
                showPopup(for: k, owner: id)
            } else if !k.alternates.isEmpty {
                let work = DispatchWorkItem { [weak self] in
                    guard let self, let t = self.tracked[id], !t.committed, !t.swipe else { return }
                    self.showPopup(for: k, owner: id)
                }
                longPress = work
                DispatchQueue.main.asyncAfter(deadline: .now() + longPressDelay, execute: work)
            }
        }
    }

    func moved(_ id: ObjectIdentifier, to p: CGPoint) {
        guard var t = tracked[id] else { return }
        if popupOwner == id, var popup = state.touch.popup {
            // A finger that hasn't really moved keeps the default choice selected.
            if !t.slid && hypot(p.x - t.start.x, p.y - t.start.y) < 8 { return }
            t.slid = true
            tracked[id] = t
            var idx = KeyboardLayout.popupIndex(at: p, geometry: popup.geometry)
            if Self.isMenu(popup.options) {
                // A menu choice only counts with the finger actually on it.
                let g = popup.geometry
                let area = CGRect(origin: g.origin, size: g.size).insetBy(dx: -6, dy: -6)
                if !area.contains(p) { idx = -1 }
            }
            if idx != popup.selected { popup.selected = idx; state.touch.popup = popup }
            return
        }
        if t.key.kind == .space {
            let dx = p.x - t.start.x
            if abs(dx) > swipeThreshold { t.swipe = true }
            state.touch.spaceSwipeOffset = t.swipe ? max(-60, min(60, dx / 3)) : 0
            tracked[id] = t
        }
    }

    func ended(_ id: ObjectIdentifier, at p: CGPoint) {
        guard let t = tracked.removeValue(forKey: id) else { return }
        finishCommon(t.key)

        if popupOwner == id, let popup = state.touch.popup {
            popupOwner = nil
            state.touch.popup = nil
            if popup.options.indices.contains(popup.selected) { run(popup.options[popup.selected].command) }
            return
        }
        if t.committed { return }

        if t.key.kind == .space && t.swipe {
            state.touch.spaceSwipeOffset = 0
            perform(.switchLanguage(forward: p.x > t.start.x))  // swipe right = next language, left = previous
            return
        }
        commit(t.key)
    }

    func cancelled(_ id: ObjectIdentifier) {
        guard let t = tracked.removeValue(forKey: id) else { return }
        finishCommon(t.key)
        if popupOwner == id { popupOwner = nil; state.touch.popup = nil }
        state.touch.spaceSwipeOffset = 0
    }

    func cancelAll() {
        for id in Array(tracked.keys) { cancelled(id) }
    }

    // MARK: Helpers

    private func finishCommon(_ key: KeySpec) {
        state.touch.pressedKeys.remove(key.id)
        longPress?.cancel(); longPress = nil
        if key.kind == .backspace { repeatTimer?.invalidate(); repeatTimer = nil }
    }

    private func showPopup(for key: KeySpec, owner: ObjectIdentifier) {
        guard !key.alternates.isEmpty else { return }
        let g = KeyboardLayout.popupGeometry(for: key, count: key.alternates.count, width: width, m: metrics)
        popupOwner = owner
        state.touch.pressedKeys.remove(key.id)
        // Characters: the first option (what a plain release types) starts selected, right above
        // the key. Menus (the emoji key's Settings) start with nothing selected, so letting go
        // without sliding onto a choice does nothing.
        state.touch.popup = KeyPopup(keyID: key.id, options: key.alternates,
                               selected: Self.isMenu(key.alternates) ? -1 : 0, geometry: g)
    }

    /// True when the popup holds commands (a menu) rather than characters to type.
    static func isMenu(_ options: [PopupOption]) -> Bool {
        !options.isEmpty && options.allSatisfy {
            switch $0.command {
            case .insert, .digit: return false
            default:              return true
            }
        }
    }

    private func run(_ command: PopupCommand) {
        switch command {
        case .insert(let text):          perform(.insert(text))
        case .digit(let system, let i):  perform(.digitVariant(system, i))
        case .panel(let panel):          perform(.showPanel(panel))
        case .toggleNumberRow:           perform(.toggleNumberRow)
        case .numberPad:                 perform(.openNumberPad)
        case .openApp:                   perform(.openApp)
        }
    }

    private func commit(_ key: KeySpec) {
        switch key.kind {
        case .character(let c):  perform(.insert(c))
        case .digit(let i):      if i < state.digits.count { perform(.insert(state.digits[i])) }
        case .shift:
            let now = Date()
            if state.shift == .locked { state.shift = .off }
            else if now.timeIntervalSince(lastShiftTap) < 0.3 { state.shift = .locked }
            else { state.shift = state.shift == .off ? .on : .off }
            lastShiftTap = now
        case .backspace:         break   // handled on touch-down
        case .space:             perform(.space)
        case .returnKey:         perform(.returnKey)
        case .symbols:           perform(.toggleSymbols)
        case .symbolPage:        state.symbolPage = state.symbolPage == 1 ? 2 : 1
        case .emoji:             perform(.showPanel(.emoji))
        case .globe:             perform(.nextKeyboard)
        case .punctuation:       if let first = key.alternates.first { run(first.command) }
        case .diacritics:        break   // popup shown on touch
        case .padToggle:         state.padWestern.toggle()
        case .padClose:          state.padMode = nil; state.padDismissed = true
        }
    }
}

/// Transparent multi-touch view placed over the drawn keys.
struct TouchSurface: UIViewRepresentable {
    let engine: TouchEngine
    let keys: [KeySpec]
    let width: CGFloat
    let metrics: KeyboardMetrics

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.engine = engine
        v.isMultipleTouchEnabled = true
        // Not .clear: in a keyboard extension iOS ignores touches on fully transparent pixels
        // (developer.apple.com/forums/thread/702798). With the Automatic theme the keys are
        // see-through, so every letter key was dead. 0.001 is invisible but still counts.
        v.backgroundColor = UIColor(white: 0, alpha: 0.001)
        return v
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        engine.keys = keys
        engine.width = width
        engine.metrics = metrics
    }

    final class TouchView: UIView {
        weak var engine: TouchEngine?

        /// Touches above the keys (top bar, emoji search) belong to the buttons drawn there.
        /// Without this, this layer sometimes took those taps, so ⚙️ etc. needed several taps.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard let engine, let top = engine.keys.map(\.frame.minY).min() else { return false }
            return point.y >= top - engine.metrics.spacing / 2 && super.point(inside: point, with: event)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { engine?.began(ObjectIdentifier(t), at: t.location(in: self)) }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { engine?.moved(ObjectIdentifier(t), to: t.location(in: self)) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { engine?.ended(ObjectIdentifier(t), at: t.location(in: self)) }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { engine?.cancelled(ObjectIdentifier(t)) }
        }
    }
}
