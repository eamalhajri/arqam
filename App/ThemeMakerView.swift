import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins

/// "Create your own": a photo, colour, gradient or art background, then the keys' colours and
/// shape. Letters are checked for readability and replaced if they would be hard to read.
/// Saving needs Arqam Plus. Photos never leave the iPhone.
struct ThemeMakerView: View {
    @Binding var settings: KeyboardSettings
    @State private var draft: CustomTheme
    @State private var photo: UIImage?
    @State private var pick: PhotosPickerItem?
    @State private var showBuy = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    static let gradients: [(String, String)] = [("#ff5f6d", "#ffc371"), ("#2193b0", "#6dd5ed"), ("#8e2de2", "#4a00e0"),
                                                ("#11998e", "#38ef7d"), ("#0f2027", "#2c5364"), ("#ee9ca7", "#ffdde1")]

    init(settings: Binding<KeyboardSettings>, draft: CustomTheme) {
        _settings = settings
        _draft = State(initialValue: draft)
    }

    private var isNew: Bool { !settings.customThemes.contains { $0.id == draft.id } }

    var body: some View {
        Form {
            Section {
                previewThumb.listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
            }
            Section {
                Picker("Background", selection: $draft.background) {
                    ForEach(CustomTheme.Background.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                backgroundOptions
                if draft.background != .color {
                    sliderRow("Blur", value: $draft.blur, range: 0...20, text: blurText)
                    sliderRow("Dim", value: $draft.dim, range: 0...0.7, text: dimText)
                }
            } header: {
                Text("Background")
            } footer: {
                if draft.background == .photo { Text("Your photo stays on this iPhone. Arqam never uploads it.") }
            }
            Section("Keys") {
                ColorPicker("Key colour", selection: keyColorBinding, supportsOpacity: false)
                sliderRow("See-through", value: seeThroughBinding, range: 0...0.4, text: seeThroughText)
                lettersRow
                ColorPicker("Return key", selection: hexBinding(\.accent), supportsOpacity: false)
                Toggle("Key borders", isOn: $draft.border)
                readability
            }
            Section("Key shape") {
                Picker("Key shape", selection: $draft.shape) {
                    ForEach(KeyShape.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                TextField("Name", text: $draft.name)
            }
            Section {
                Button(settings.plus ? loc("Save and use") : loc("Save and use · Plus")) { save() }
                    .frame(maxWidth: .infinity).font(.headline)
                if !isNew {
                    Button("Delete theme", role: .destructive) { delete() }.frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(isNew ? loc("Create your own") : loc("Edit theme"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { SwiftUI.ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .onChange(of: pick) { _, item in loadPhoto(item) }
        .onAppear { if draft.hasPhoto, photo == nil { photo = loadFile("custom-\(draft.id)-src.jpg") } }
        .sheet(isPresented: $showBuy) {
            BuySheet(focus: .maker, settings: $settings, onDone: { unlocked in if unlocked { commit() } },
                     makerPreview: AnyView(previewThumb.frame(maxWidth: 300)))
        }
    }

    // MARK: Pieces

    private var keyColorBinding: Binding<Color> {
        Binding(get: { HexColor.color(draft.key) },
                set: { draft.key = HexColor.string(from: $0); draft.keyAlpha = max(draft.keyAlpha, 0.6) })
    }

    private var seeThroughBinding: Binding<Double> {
        Binding(get: { 1 - draft.keyAlpha }, set: { draft.keyAlpha = 1 - $0 })
    }

    private var blurText: String { String(Int(draft.blur)) }
    private var dimText: String { String(Int(draft.dim * 100)) + "%" }

    private var seeThroughText: String {
        let percent = Int((1 - draft.keyAlpha) * 100)
        return "\(percent)%"
    }

    private var inkBinding: Binding<Color> {
        Binding(get: { HexColor.color(draft.resolved.ink) }, set: { draft.ink = HexColor.string(from: $0) })
    }

    private var lettersRow: some View {
        let auto = draft.ink == "auto"
        return HStack {
            Text("Letters")
            Spacer()
            Button("Auto") { draft.ink = "auto" }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                .tint(auto ? Color.accentColor : Color.secondary)
            ColorPicker("Letters", selection: inkBinding, supportsOpacity: false).labelsHidden()
        }
    }

    private var previewThumb: some View {
        KeyboardThumbnail(palette: Palette(custom: draft), scheme: scheme, picture: previewPicture, blur: draft.blur / 3)
    }

    private var previewPicture: UIImage? {
        switch draft.background {
        case .color: return nil
        case .photo: return photo
        case .art:
            return Bundle.main.path(forResource: "thumb-\(draft.art)", ofType: "jpg").flatMap(UIImage.init(contentsOfFile:))
        case .gradient: return Self.gradientImage(draft.gradientFrom, draft.gradientTo, size: CGSize(width: 240, height: 156))
        }
    }

    @ViewBuilder private var backgroundOptions: some View {
        switch draft.background {
        case .photo:
            PhotosPicker(selection: $pick, matching: .images) {
                Label(photo == nil ? loc("Choose a photo") : loc("Change photo"), systemImage: "photo.on.rectangle")
            }
        case .color:
            ColorPicker("Colour", selection: hexBinding(\.color), supportsOpacity: false)
        case .gradient:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(Self.gradients.enumerated()), id: \.offset) { _, g in
                        Button { draft.gradientFrom = g.0; draft.gradientTo = g.1 } label: {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [HexColor.color(g.0), HexColor.color(g.1)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 44, height: 44)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(
                                    draft.gradientFrom == g.0 && draft.gradientTo == g.1 ? Color.accentColor : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            ColorPicker("From", selection: hexBinding(\.gradientFrom), supportsOpacity: false)
            ColorPicker("To", selection: hexBinding(\.gradientTo), supportsOpacity: false)
        case .art:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], spacing: 8) {
                ForEach(Premium.artNames, id: \.self) { art in
                    Button { draft.art = art } label: {
                        Group {
                            if let path = Bundle.main.path(forResource: "thumb-\(art)", ofType: "jpg"),
                               let img = UIImage(contentsOfFile: path) {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                HexColor.color(Premium.artBase[art] ?? "#333333")
                            }
                        }
                        .frame(width: 46, height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(draft.art == art ? Color.accentColor : .clear, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var readability: some View {
        let r = draft.resolved
        return HStack(spacing: 6) {
            if r.inkChanged {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Those letters were hard to read, so Arqam uses")
                RoundedRectangle(cornerRadius: 3).fill(HexColor.color(r.ink)).frame(width: 14, height: 14)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary))
                Text("instead")
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Easy to read") + Text(String(format: " · %.1f:1", r.ratio))
            }
        }
        .font(.footnote)
    }

    private func sliderRow(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, text: String) -> some View {
        HStack {
            Text(title)
            Slider(value: value, in: range)
            Text(text).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
        }
    }

    private func hexBinding(_ kp: WritableKeyPath<CustomTheme, String>) -> Binding<Color> {
        Binding(get: { HexColor.color(draft[keyPath: kp]) }, set: { draft[keyPath: kp] = HexColor.string(from: $0) })
    }

    // MARK: Photo

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
            let small = Self.downscale(img, maxSide: 1600)
            let avg = Self.averageColor(small)
            let light = HexColor.luminance(avg) > 0.35
            await MainActor.run {
                photo = small
                draft.background = .photo
                draft.hasPhoto = true
                draft.photoAverage = avg
                draft.dim = light ? 0 : 0.15
                draft.key = light ? "#ffffff" : "#151515"
                draft.keyAlpha = light ? 0.88 : 0.8
                draft.ink = "auto"
            }
        }
    }

    static func downscale(_ img: UIImage, maxSide: CGFloat) -> UIImage {
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: (img.size.width * s).rounded(), height: (img.size.height * s).rounded())
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }

    static func averageColor(_ img: UIImage) -> String {
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        let tiny = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
            img.draw(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        guard let cg = tiny.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return "#555555" }
        let bgr = cg.bitmapInfo.contains(.byteOrder32Little)
        let r = Double(bgr ? p[2] : p[0]), g = Double(p[1]), b = Double(bgr ? p[0] : p[2])
        return HexColor.hex(r, g, b)
    }

    static func gradientImage(_ a: String, _ b: String, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor(HexColor.color(a)).cgColor, UIColor(HexColor.color(b)).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(grad, start: .zero, end: CGPoint(x: size.width * 0.35, y: size.height), options: [])
            }
        }
    }

    // MARK: Saving

    private func save() {
        if settings.plus { commit() } else { showBuy = true }
    }

    /// Writes the finished background (blur applied) for the keyboard, then saves and uses the theme.
    private func commit() {
        var t = draft
        t.name = t.name.trimmingCharacters(in: .whitespaces).isEmpty ? loc("My theme") : t.name
        t.savedAt = Date().timeIntervalSince1970
        if let folder = AssetBundle.groupFolder {
            if t.background == .photo, let photo {
                try? photo.jpegData(compressionQuality: 0.85)?.write(to: folder.appendingPathComponent("custom-\(t.id)-src.jpg"))
            }
            if let file = t.imageFile, let img = renderBackground(t) {
                try? img.jpegData(compressionQuality: 0.85)?.write(to: folder.appendingPathComponent(file))
            }
        }
        if let i = settings.customThemes.firstIndex(where: { $0.id == t.id }) {
            settings.customThemes[i] = t
        } else {
            settings.customThemes.append(t)
        }
        settings.styleTheme = "c:" + t.id
        dismiss()
    }

    private func renderBackground(_ t: CustomTheme) -> UIImage? {
        let size = CGSize(width: 1200, height: 780)
        let source: UIImage?
        switch t.background {
        case .color: return nil
        case .photo: source = photo
        case .art: source = AssetBundle.artURL(t.art).flatMap { UIImage(contentsOfFile: $0.path) }
        case .gradient: source = Self.gradientImage(t.gradientFrom, t.gradientTo, size: size)
        }
        guard let source else { return nil }
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        let filled = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let s = max(size.width / source.size.width, size.height / source.size.height)
            let w = source.size.width * s, h = source.size.height * s
            source.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        guard t.blur > 0, let ci = CIImage(image: filled) else { return filled }
        let f = CIFilter.gaussianBlur()
        f.inputImage = ci.clampedToExtent()
        f.radius = Float(t.blur * 3)
        let context = CIContext()
        guard let out = f.outputImage?.cropped(to: ci.extent), let cg = context.createCGImage(out, from: ci.extent) else { return filled }
        return UIImage(cgImage: cg)
    }

    private func delete() {
        if let folder = AssetBundle.groupFolder {
            for name in ["custom-\(draft.id).jpg", "custom-\(draft.id)-src.jpg"] {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
        }
        settings.customThemes.removeAll { $0.id == draft.id }
        if settings.styleTheme == "c:" + draft.id { settings.styleTheme = nil }
        dismiss()
    }

    private func loadFile(_ name: String) -> UIImage? {
        guard let url = AssetBundle.groupFolder?.appendingPathComponent(name) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
