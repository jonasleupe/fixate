import SwiftUI

struct HomeView: View {
    @Bindable private var settings = ReaderSettings.shared
    @State private var link = ""
    @State private var reader: ReaderModel?
    @FocusState private var linkFocused: Bool

    private let sample = "Fixate guides your eyes through text with artificial fixation points. You focus on the highlighted start of each word and let your brain complete the rest."

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(Bionic.attributed(sample, ratio: ReaderSettings.ratio, enabled: settings.bionic, size: settings.fontSize, relativeTo: nil))
                        .lineSpacing(settings.fontSize * 0.29)
                        .foregroundStyle(settings.theme.foreground)
                        .padding(.vertical, 8)
                        .listRowBackground(settings.theme.background)
                        .animation(.default, value: settings.fontSize)
                }

                Section("Read a link") {
                    HStack {
                        TextField("https://…", text: $link)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($linkFocused)
                            .submitLabel(.go)
                            .onSubmit(openLink)
                        Button("Paste", systemImage: "doc.on.clipboard") {
                            if let s = UIPasteboard.general.string { link = s; openLink() }
                        }
                        .labelStyle(.iconOnly)
                    }
                    Button("Open in Reader", action: openLink)
                        .disabled(ArticleExtractor.firstURL(in: normalized(link)) == nil)
                }

                Section("Reading") {
                    Toggle("Bionic reading", isOn: $settings.bionic)
                    TextSizeControl(size: $settings.fontSize)
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(ReaderTheme.allCases) { Text($0.label).tag($0) }
                    }
                    VStack(alignment: .leading) {
                        Text("Read-aloud speed")
                        HStack {
                            Image(systemName: "tortoise").foregroundStyle(.secondary)
                            Slider(value: $settings.speechRate, in: ReaderSettings.rateRange, step: 0.02)
                            Image(systemName: "hare").foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    SetupRow(icon: "square.and.arrow.up", title: "From any app",
                             detail: "Tap Share on a web page or link and choose Fixate. If you don’t see it, scroll the app row to the end, tap More and add it to Favorites.")
                    SetupRow(icon: "safari", title: "Safari extension",
                             detail: "Settings → Apps → Safari → Extensions → Fixate → turn on, and allow it on all websites. Then tap the page menu in Safari’s address bar and choose Fixate to bold any page in place, or open its reader view.")
                    SetupRow(icon: "speaker.wave.2", title: "Read aloud",
                             detail: "Tap the speaker in the reader. Words light up as they are spoken; tap any word to jump there. Better voices: Settings → Accessibility → Read & Speak → Voices.")
                } header: {
                    Text("How to use")
                }
            }
            .navigationTitle("Fixate")
        }
        .sheet(item: $reader) { model in
            // Same look as the share sheet; the sheet draws its own grabber.
            ReaderScreen(model: model) { reader = nil }
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(38)
        }
        #if DEBUG
        // `-FixateTestURL <url>` launch argument opens the reader directly (device testing).
        .task {
            if let s = UserDefaults.standard.string(forKey: "FixateTestURL"), let url = URL(string: s) {
                reader = ReaderModel(input: .url(url))
            }
        }
        #endif
    }

    private func normalized(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t.contains("://") || t.contains(" ") { return t }
        return "https://" + t
    }

    private func openLink() {
        guard let url = ArticleExtractor.firstURL(in: normalized(link)) else { return }
        linkFocused = false
        reader = ReaderModel(input: .url(url))
    }
}

private struct SetupRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 28)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Typography.font(size: 17, weight: .semibold, relativeTo: .headline))
                Text(detail).font(Typography.font(size: 15, relativeTo: .subheadline)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
