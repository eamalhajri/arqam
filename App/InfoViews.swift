import SwiftUI

/// Explains what "Allow Full Access" does — and what Arqam never does.
struct FullAccessView: View {
    @State private var lastConfirmed = FullAccessStatus.lastConfirmed

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: lastConfirmed != nil ? "checkmark.shield.fill" : "shield")
                        .font(.title2)
                        .foregroundStyle(lastConfirmed != nil ? .green : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lastConfirmed != nil ? "Full Access is on" : "Full Access not detected yet")
                            .font(.headline)
                        if let date = lastConfirmed {
                            Text("Last confirmed by the keyboard: \(date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("Open the keyboard once in any app after turning it on.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("What Full Access lets Arqam do") {
                Label("Collect text you copy, for the clipboard and the paste suggestion", systemImage: "doc.on.clipboard")
                Label("Share your settings and saved clips between this app and the keyboard", systemImage: "arrow.left.arrow.right")
            }

            Section("What Arqam never does") {
                Label("It has no internet access and sends nothing anywhere", systemImage: "wifi.slash")
                Label("It doesn't store what you type, only a count of words for suggestions, kept on this iPhone", systemImage: "lock")
                Label("It learns nothing in password, email, web address or number fields", systemImage: "eye.slash")
                Label("No ads, no tracking, no accounts", systemImage: "hand.raised")
            }

            Section {
                Text("Without Full Access, Arqam still works fully for typing: number row, languages, emoji, number pad and suggestions. Only the automatic clipboard and settings shared with this app need it. iOS shows the same warning for every keyboard that asks.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section("Turn it on or off") {
                Text("Settings › General › Keyboard › Keyboards › Arqam › Allow Full Access")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            if OpenTiming.isTestFlight { KeyboardSpeedSection() }
        }
        .navigationTitle("Full Access")
        .onAppear { lastConfirmed = FullAccessStatus.lastConfirmed }
    }
}

/// Plain-language privacy summary, with a link to the full policy.
struct PrivacyView: View {
    var body: some View {
        List {
            Section {
                Text("Arqam collects no data. Everything it learns or saves stays on your iPhone. The keyboard never connects to the internet; the app only contacts Apple's App Store for purchases.")
                    .font(.headline)
                    .padding(.vertical, 4)
            }
            Section("Stored only on this iPhone") {
                Label("Your settings", systemImage: "gearshape")
                Label("Word counts for suggestions (not your sentences)", systemImage: "text.word.spacing")
                Label("Clipboard items you copy or save", systemImage: "doc.on.clipboard")
                Label("Your most used emoji", systemImage: "face.smiling")
                Label("Photos you use in your own themes", systemImage: "photo")
            }
            Section("You're in control") {
                Label("Turn off suggestions or learning at any time", systemImage: "switch.2")
                Label("Clear typing history from Suggestions", systemImage: "trash")
                Label("Delete clips one by one, or clear recent ones", systemImage: "doc.on.clipboard")
                Label("Deleting the app removes everything", systemImage: "xmark.app")
            }
            Section {
                Link(destination: AppInfo.privacyPolicyURL) {
                    Label("Read the full privacy policy", systemImage: "doc.text")
                }
            }
        }
        .navigationTitle("Privacy")
    }
}

/// TestFlight only: the keyboard's last openings, to find what makes it slow (English only).
private struct KeyboardSpeedSection: View {
    @State private var entries = OpenTiming.load()

    var body: some View {
        Section {
            if entries.isEmpty {
                Text(verbatim: "Open the keyboard a few times in any app, then come back here.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { _, e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(e.date.formatted(date: .omitted, time: .standard))  ·  \(e.cold ? "COLD start" : "warm")")
                        .font(.subheadline.bold())
                    Text(verbatim: "start \(e.startMs) ms · prepare \(e.prepareMs) ms · show \(e.showMs) ms · memory \(e.memoryMB) MB")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Button(role: .destructive) { OpenTiming.clear(); entries = [] } label: { Text(verbatim: "Clear") }
        } header: {
            Text(verbatim: "Keyboard speed (TestFlight only)")
        } footer: {
            Text(verbatim: "Take a screenshot of this list and send it to the developer.")
        }
        .onAppear { entries = OpenTiming.load() }
    }
}
