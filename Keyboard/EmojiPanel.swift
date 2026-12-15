import SwiftUI
import UIKit

/// Emoji data bundled with the keyboard (emoji.json, Emoji 15.0 so every one shows on iOS 17+).
/// Source: unicode-emoji-json (MIT).
struct EmojiGroup: Decodable, Identifiable {
    let name: String
    let icon: String
    let emojis: [String]
    var id: String { name }

    /// Loaded the first time the emoji panel opens; freed on a memory warning.
    private static var cache: [EmojiGroup]?

    static var all: [EmojiGroup] {
        if let cache { return cache }
        guard let url = Bundle.main.url(forResource: "emoji", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let groups = try? JSONDecoder().decode([EmojiGroup].self, from: data) else { return [] }
        cache = groups
        return groups
    }

    static func purge() { cache = nil }
}

/// Emoji, swiped side to side like the iPhone and SwiftKey emoji keyboards.
/// "Most used" comes first; the category bar follows as you swipe and jumps when tapped.
///
/// The grid is a UIKit collection view that recycles its cells: only the ~50 emoji on screen
/// exist at any time, however far you swipe. (A SwiftUI grid per category kept every emoji it
/// had shown in memory, and iOS stops a keyboard that goes over its small memory limit.)
struct EmojiPanel: View {
    @ObservedObject var state: KeyboardState
    let m: KeyboardMetrics
    let perform: (KeyAction) -> Void

    @State private var visible: String? = nil
    @State private var jump: EmojiGrid.Jump? = nil
    /// "Most used" as it was when the panel opened, so it doesn't reshuffle under your finger.
    @State private var most: [String]? = nil
    private var groups: [EmojiGroup] { EmojiGroup.all }

    private var sections: [EmojiGrid.Section] {
        var list: [EmojiGrid.Section] = []
        let most = self.most ?? state.mostUsedEmoji
        if !most.isEmpty { list.append(EmojiGrid.Section(id: "most", title: loc("Most used"), emojis: most)) }
        for g in groups { list.append(EmojiGrid.Section(id: g.name, title: loc(g.name), emojis: g.emojis)) }
        return list
    }

    var body: some View {
        let sections = self.sections
        VStack(spacing: 0) {
            // Search (opens the letter keys; results appear above them) · current category.
            HStack(spacing: 8) {
                Button { perform(.startEmojiSearch) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                        Text(loc("Search emoji"))
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 14)).foregroundColor(.secondary)
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(Capsule().fill(Color.primary.opacity(0.1)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Text((sections.first { $0.id == visible } ?? sections.first)?.title.uppercased() ?? "")
                    .font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 130, alignment: .trailing)
            }
            .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 4)

            // The grid shows exactly the number of rows chosen in the app (3–7): the cells are sized
            // to fit them in the space available.
            GeometryReader { g in
                let rows = CGFloat(min(max(state.settings.emojiRows, 3), 7))
                let cell = max(24, (g.size.height / rows).rounded(.down))
                EmojiGrid(sections: sections, cell: cell, visible: $visible, jump: jump) { e in
                    perform(.insert(e))
                    state.noteEmoji(e)
                }
            }
            .frame(maxHeight: .infinity)

            // Bottom bar: ABC · categories · delete
            HStack(spacing: 0) {
                Button { perform(.showPanel(.keys)) } label: {
                    Text(state.language.lettersLabel).font(.system(size: 15, weight: .semibold))
                        .frame(width: 48, height: 36)
                }
                HStack(spacing: 0) {
                    if sections.first?.id == "most" { categoryButton("🕘", id: "most", current: sections.first?.id) }
                    ForEach(groups) { g in categoryButton(g.icon, id: g.name, current: sections.first?.id) }
                }
                .frame(maxWidth: .infinity)
                Button { perform(.backspace) } label: {
                    Image(systemName: "delete.left").font(.system(size: 18)).frame(width: 48, height: 36)
                }
            }
            .foregroundColor(.primary)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06))
        }
        .onAppear { most = state.mostUsedEmoji }
    }

    private func categoryButton(_ icon: String, id: String, current first: String?) -> some View {
        let selected = (visible ?? first) == id
        return Button {
            visible = id
            jump = EmojiGrid.Jump(section: id, serial: (jump?.serial ?? 0) + 1)
        } label: {
            Text(icon).font(.system(size: 18)).frame(maxWidth: .infinity, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Color.primary.opacity(0.14) : .clear))
        }
        .buttonStyle(.plain)
    }
}

/// Horizontally scrolling emoji grid with recycled cells.
struct EmojiGrid: UIViewRepresentable {
    struct Section: Equatable { let id: String; let title: String; let emojis: [String] }
    /// A request to scroll to a category; `serial` makes tapping the same one again work.
    struct Jump: Equatable { let section: String; let serial: Int }

    let sections: [Section]
    let cell: CGFloat
    @Binding var visible: String?
    let jump: Jump?
    let onTap: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UICollectionView {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.itemSize = CGSize(width: cell + 2, height: cell)
        layout.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 8)
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.showsHorizontalScrollIndicator = false
        view.alwaysBounceVertical = false
        view.register(EmojiCell.self, forCellWithReuseIdentifier: EmojiCell.reuseID)
        view.dataSource = context.coordinator
        view.delegate = context.coordinator
        let hold = UILongPressGestureRecognizer(target: context.coordinator,
                                                action: #selector(Coordinator.longPress(_:)))
        hold.minimumPressDuration = 0.35
        hold.delegate = context.coordinator
        view.addGestureRecognizer(hold)
        context.coordinator.sections = sections
        return view
    }

    func updateUIView(_ view: UICollectionView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.sections != sections {
            c.sections = sections
            view.reloadData()
        }
        if let layout = view.collectionViewLayout as? UICollectionViewFlowLayout,
           layout.itemSize.height != cell {
            layout.itemSize = CGSize(width: cell + 2, height: cell)
            view.reloadData()
        }
        if let jump, jump != c.lastJump, let index = sections.firstIndex(where: { $0.id == jump.section }) {
            c.lastJump = jump
            c.scroll(view, toSection: index)
        }
    }

    final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
        var parent: EmojiGrid
        var sections: [Section] = []
        var lastJump: Jump?
        private var jumping = false

        init(_ parent: EmojiGrid) { self.parent = parent }

        func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            sections[section].emojis.count
        }

        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: EmojiCell.reuseID, for: indexPath)
            if let cell = cell as? EmojiCell, sections.indices.contains(indexPath.section) {
                let list = sections[indexPath.section].emojis
                if list.indices.contains(indexPath.item) {
                    cell.set(EmojiTones.display(list[indexPath.item]), size: parent.cell * 0.7)
                }
            }
            return cell
        }

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
            collectionView.deselectItem(at: indexPath, animated: false)
            guard sections.indices.contains(indexPath.section),
                  sections[indexPath.section].emojis.indices.contains(indexPath.item) else { return }
            parent.onTap(EmojiTones.display(sections[indexPath.section].emojis[indexPath.item]))
        }

        // MARK: Skin tones (long-press an emoji that has them)

        private var tonePopup: TonePopup?
        private var tonePath: IndexPath?

        private func emoji(at path: IndexPath) -> String? {
            guard sections.indices.contains(path.section),
                  sections[path.section].emojis.indices.contains(path.item) else { return nil }
            return sections[path.section].emojis[path.item]
        }

        /// Only emoji with skin tones react to a long-press; others keep their normal tap.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let view = g.view as? UICollectionView,
                  let path = view.indexPathForItem(at: g.location(in: view)),
                  let e = emoji(at: path) else { return false }
            return EmojiTones.supportsTones(e)
        }

        @objc func longPress(_ g: UILongPressGestureRecognizer) {
            guard let view = g.view as? UICollectionView else { return }
            switch g.state {
            case .began:
                guard let path = view.indexPathForItem(at: g.location(in: view)),
                      let e = emoji(at: path), let cell = view.cellForItem(at: path) else { return }
                // The strip goes on the keyboard's top view so it can sit above the finger.
                var host: UIView = view
                while let s = host.superview, !(s is UIWindow) { host = s }
                let frame = cell.convert(cell.bounds, to: host)
                let popup = TonePopup(options: EmojiTones.variants(of: e), cell: parent.cell,
                                      current: EmojiTones.display(e))
                popup.place(above: frame, in: host.bounds)
                host.addSubview(popup)
                tonePopup = popup
                tonePath = path
                UISelectionFeedbackGenerator().selectionChanged()
            case .changed:
                if let popup = tonePopup { popup.select(at: g.location(in: popup)) }
            case .ended:
                if let popup = tonePopup, let path = tonePath {
                    popup.select(at: g.location(in: popup))
                    let chosen = popup.selectedEmoji
                    EmojiTones.remember(chosen)
                    parent.onTap(chosen)
                    view.reloadItems(at: [path])
                }
                closeTones()
            default:
                closeTones()
            }
        }

        private func closeTones() {
            tonePopup?.removeFromSuperview()
            tonePopup = nil
            tonePath = nil
        }

        func scroll(_ view: UICollectionView, toSection index: Int) {
            view.layoutIfNeeded()
            guard view.numberOfItems(inSection: index) > 0,
                  let attrs = view.layoutAttributesForItem(at: IndexPath(item: 0, section: index)) else { return }
            let maxX = max(0, view.contentSize.width - view.bounds.width)
            jumping = true
            view.setContentOffset(CGPoint(x: min(max(0, attrs.frame.minX - 6), maxX), y: 0), animated: false)
            jumping = false
        }

        /// Keeps the category bar in step with what's on screen.
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !jumping, let view = scrollView as? UICollectionView else { return }
            let probe = CGPoint(x: view.contentOffset.x + 12, y: parent.cell / 2)
            guard let path = view.indexPathForItem(at: probe), sections.indices.contains(path.section) else { return }
            let id = sections[path.section].id
            if parent.visible != id {
                DispatchQueue.main.async { [weak self] in self?.parent.visible = id }
            }
        }
    }
}

/// The skin-tone strip shown while holding an emoji: slide to a tone and lift to type it.
final class TonePopup: UIView {
    private let options: [String]
    private let cellW: CGFloat
    private var labels: [UILabel] = []
    private(set) var selected: Int
    var selectedEmoji: String { options[selected] }

    init(options: [String], cell: CGFloat, current: String) {
        self.options = options
        self.cellW = cell + 2
        self.selected = options.firstIndex(of: current) ?? 0
        super.init(frame: CGRect(x: 0, y: 0, width: cellW * CGFloat(options.count) + 8, height: cell + 8))
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 2)
        for (i, e) in options.enumerated() {
            let l = UILabel(frame: CGRect(x: 4 + CGFloat(i) * cellW, y: 4, width: cellW, height: cell))
            l.text = e
            l.textAlignment = .center
            l.font = .systemFont(ofSize: cell * 0.68)
            l.layer.cornerRadius = 8
            l.layer.masksToBounds = true
            addSubview(l)
            labels.append(l)
        }
        highlight()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Above the held emoji, inside the keyboard; never under the finger when there's room.
    func place(above key: CGRect, in bounds: CGRect) {
        var x = key.midX - frame.width / 2
        x = min(max(4, x), bounds.width - frame.width - 4)
        let y = max(0, key.minY - frame.height - 4)
        frame.origin = CGPoint(x: x, y: y)
    }

    func select(at p: CGPoint) {
        let i = Int(((p.x - 4) / cellW).rounded(.down))
        let clamped = min(max(0, i), options.count - 1)
        if clamped != selected {
            selected = clamped
            highlight()
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func highlight() {
        for (i, l) in labels.enumerated() {
            l.backgroundColor = i == selected ? tintColor.withAlphaComponent(0.35) : .clear
        }
    }
}

/// One emoji in the grid. Reused as the grid scrolls.
final class EmojiCell: UICollectionViewCell {
    static let reuseID = "emoji"
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            label.topAnchor.constraint(equalTo: contentView.topAnchor),
            label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        contentView.layer.cornerRadius = 8
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func set(_ emoji: String, size: CGFloat) {
        if label.font.pointSize != size { label.font = .systemFont(ofSize: size) }
        label.text = emoji
    }

    override var isHighlighted: Bool {
        didSet { contentView.backgroundColor = isHighlighted ? UIColor.label.withAlphaComponent(0.12) : .clear }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        label.text = nil
        contentView.backgroundColor = .clear
    }
}

/// Small in-keyboard panels opened from the emoji key's long-press menu.
struct QuickPanel: View {
    @ObservedObject var state: KeyboardState
    let panel: KeyboardPanel
    let perform: (KeyAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("Done") { perform(.showPanel(.keys)) }.font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            ScrollView {
                VStack(spacing: 0) { content }
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.primary.opacity(0.07)))
                    .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .foregroundColor(.primary)
    }

    private var title: String {
        switch panel {
        case .numberTypes: return loc("Number type")
        case .languages:   return loc("Language")
        default:           return loc("Keyboard settings")
        }
    }

    @ViewBuilder private var content: some View {
        switch panel {
        case .numberTypes:
            // The switch sits with the choice it changes, and the line under it says what a pick does.
            Toggle("Match digits to language", isOn: Binding(get: { state.settings.matchLanguage },
                                                            set: { state.setMatchLanguage($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            note(state.settings.matchLanguage
                 ? loc("On: the type you pick is for this language only:") + " " + state.language.displayName
                 : loc("Off: the type you pick is used for every language."))
            ForEach(state.settings.numeralOrder) { system in
                rowButton(system.displayName, detail: system.keyLabel, checked: system == state.rowSystem) {
                    state.setRowSystem(system)
                }
            }
            note(loc("Turn on more number types, and set their order, in the Arqam app."))
        case .languages:
            ForEach(state.settings.enabledLanguages) { lang in
                rowButton(lang.displayName, detail: lang.code, checked: lang == state.language) {
                    state.selectLanguage(lang)
                }
            }
            note(loc("Tip: swipe the space bar left or right to change language. Turn on more languages and set their order in the Arqam app."))
        default:
            Toggle("Number row", isOn: Binding(get: { state.settings.showNumberRow },
                                               set: { _ in state.toggleNumberRow() }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Word suggestions", isOn: Binding(get: { state.settings.suggestionsOn },
                                                    set: { state.setSuggestionsOn($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Learn from my typing", isOn: Binding(get: { state.settings.learnWords },
                                                        set: { state.setLearnWords($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Clipboard", isOn: Binding(get: { state.settings.clipboardOn },
                                             set: { state.setClipboardOn($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            rowButton(loc("Clipboard"), detail: "\(state.clips.count)", checked: false) { perform(.showPanel(.clipboard)) }
            rowButton(loc("Number pad"), detail: "", checked: false) { perform(.openNumberPad) }
            rowButton(loc("Number type"), detail: state.rowSystem.keyLabel, checked: false) { perform(.showPanel(.numberTypes)) }
            rowButton(loc("Language"), detail: state.language.code, checked: false) { perform(.showPanel(.languages)) }
            rowButton(loc("All settings in the Arqam app"), detail: "", checked: false) { perform(.openApp) }
        }
    }

    private func rowButton(_ title: String, detail: String, checked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(detail).foregroundColor(.secondary).environment(\.layoutDirection, .leftToRight)
                Image(systemName: checked ? "checkmark" : "chevron.right")
                    .foregroundColor(checked ? .accentColor : .secondary)
                    .opacity(checked || panel == .settings ? 1 : 0)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 10)
    }
}
