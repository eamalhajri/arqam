import SwiftUI

/// Every theme shown as a small keyboard in its colours, so you see it before choosing.
struct ThemesView: View {
    @Binding var settings: KeyboardSettings
    @Environment(\.colorScheme) private var scheme

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(KeyboardTheme.allCases) { theme in
                    Button { withAnimation(.snappy) { settings.theme = theme } } label: {
                        VStack(spacing: 8) {
                            ZStack(alignment: .bottom) {
                                if theme == .system {
                                    // Automatic: dark and light together, as it follows the iPhone.
                                    ZStack(alignment: .bottomTrailing) {
                                        KeyboardThumbnail(theme: .system, scheme: .dark)
                                            .padding(.trailing, 22).padding(.bottom, 22)
                                        KeyboardThumbnail(theme: .system, scheme: .light)
                                            .padding(.leading, 22).padding(.top, 22)
                                            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                                    }
                                } else {
                                    KeyboardThumbnail(theme: theme, scheme: scheme)
                                }
                                if settings.theme == theme {
                                    Label("Selected", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .padding(.bottom, 6)
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(settings.theme == theme ? Color.accentColor : .clear, lineWidth: 3))
                            Text(theme.title).font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(settings.theme == theme ? .isSelected : [])
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Themes")
    }
}

/// A miniature keyboard drawn in a theme's colours: top bar, letter rows and bottom row.
struct KeyboardThumbnail: View {
    let theme: KeyboardTheme
    let scheme: ColorScheme

    private static let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var body: some View {
        let p = Palette.make(theme, system: scheme)
        let textScheme = p.scheme ?? scheme
        let background = p.background ?? (scheme == .dark
            ? Color(red: 0.17, green: 0.17, blue: 0.18)
            : Color(red: 0.82, green: 0.83, blue: 0.86))
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(Color.primary.opacity(0.12)).frame(width: 16, height: 7)
                }
            }
            .frame(height: 10)
            ForEach(Array(Self.rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: 2) {
                    if r == 2 { key(p.special, "") .frame(width: 13) }
                    ForEach(Array(row), id: \.self) { ch in key(p.key, String(ch)) }
                    if r == 2 { key(p.special, "") .frame(width: 13) }
                }
                .padding(.horizontal, r == 1 ? 6 : 0)
            }
            HStack(spacing: 2) {
                key(p.special, "").frame(width: 18)
                key(p.key, "")
                key(p.accent, "").frame(width: 18)
            }
        }
        .padding(5)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .environment(\.colorScheme, textScheme)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func key(_ fill: Color, _ letter: String) -> some View {
        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(fill)
            .overlay(Text(letter).font(.system(size: 6.5, weight: .medium)).foregroundStyle(.primary))
            .frame(maxWidth: .infinity)
            .frame(height: 15)
    }
}
