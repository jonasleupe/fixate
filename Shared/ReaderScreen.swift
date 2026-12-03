import SwiftUI

/// The reader sheet, styled after Little Dia: grey outer chrome with a faint
/// rainbow bleed, a grabber and toolbar, and a white inner sheet whose dashed
/// panel holds the article. Read-aloud floats over the panel's bottom edge.
struct ReaderScreen: View {
    @State var model: ReaderModel
    let onClose: () -> Void

    @Bindable private var settings = ReaderSettings.shared
    @State private var showOptions = false
    @State private var playerHeight: CGFloat = 64

    private var theme: ReaderTheme { settings.theme }

    var body: some View {
        ZStack {
            theme.chrome.ignoresSafeArea()
            bleed.ignoresSafeArea()

            VStack(spacing: 0) {
                Capsule()
                    .fill(Color(uiColor: UIColor(hex: 0xCCCCCC)).opacity(0.9))
                    .frame(width: 58, height: 4)
                    .padding(.top, 5)

                toolbar
                    .padding(.horizontal, 16)
                    .padding(.top, 7)
                    .padding(.bottom, 10)

                innerSheet
                    .padding(.horizontal, 8)
            }
        }
        .interBody()
        .tint(theme.foreground)
        .preferredColorScheme(theme.colorScheme)
        .task { model.start() }
        .onChange(of: settings.speechRate) { _, rate in model.speech.applyRate(Float(rate)) }
        .onAppear { model.speech.rate = Float(settings.speechRate) }
        .onDisappear { model.speech.stop() }
    }

    // MARK: Chrome

    /// Little Dia's tall rainbow gradient, blurred and nearly transparent.
    private var bleed: some View {
        GeometryReader { geo in
            LinearGradient(
                stops: [
                    .init(color: Color(uiColor: UIColor(hex: 0x340B05)), location: 0),
                    .init(color: Color(uiColor: UIColor(hex: 0x0358F7)), location: 0.18),
                    .init(color: Color(uiColor: UIColor(hex: 0x5092C7)), location: 0.28),
                    .init(color: Color(uiColor: UIColor(hex: 0xE1ECFE)), location: 0.41),
                    .init(color: Color(uiColor: UIColor(hex: 0xFFD400)), location: 0.59),
                    .init(color: Color(uiColor: UIColor(hex: 0xFA3D1D)), location: 0.68),
                    .init(color: Color(uiColor: UIColor(hex: 0xFD02F5)), location: 0.80),
                    .init(color: .white, location: 1),
                ],
                startPoint: .bottom, endPoint: .top
            )
            .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.3)
            .blur(radius: 24)
            .opacity(0.08)
            .position(x: geo.size.width / 2, y: geo.size.height * 0.75)
        }
        .allowsHitTesting(false)
    }

    private var title: String {
        if let article = model.article { return article.host.isEmpty ? "Fixate" : article.host }
        return "Fixate"
    }

    private var toolbar: some View {
        ZStack {
            Text(title)
                .font(Typography.font(size: 17, weight: .semibold, relativeTo: .headline))
                .tracking(-0.43)
                .foregroundStyle(theme.foreground)
                .lineLimit(1)
                .padding(.horizontal, 100)

            HStack(spacing: 4) {
                if model.canGoBack {
                    plainButton("Back", symbol: "chevron.backward") { model.goBack() }
                }
                plainButton("Close", symbol: "xmark") { onClose() }

                Spacer()

                plainButton("Reading options", symbol: "textformat.size") { showOptions = true }
                    .popover(isPresented: $showOptions) {
                        ReaderOptions(settings: settings)
                            .presentationCompactAdaptation(.popover)
                    }

                Button {
                    model.speech.togglePlayPause()
                } label: {
                    Image(systemName: model.speech.isPlaying ? "pause.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.background)
                        .frame(width: 36, height: 36)
                        .background(theme.action, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .disabled(!model.speech.hasContent && !model.speech.isActive)
                .opacity(model.speech.hasContent || model.speech.isActive ? 1 : 0.35)
                .accessibilityLabel(model.speech.isPlaying ? "Pause" : "Read aloud")
            }
        }
        .frame(height: 44)
    }

    private func plainButton(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(theme.secondary)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
    }

    // MARK: Inner sheet

    private var innerSheet: some View {
        ZStack(alignment: .bottom) {
            // The article fills the inner sheet edge to edge and runs under the
            // home indicator; the page's own padding keeps text clear of the edges.
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 38, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 38))
                .ignoresSafeArea(edges: .bottom)

            if model.speech.isActive {
                PlayerBar(speech: model.speech, theme: theme)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { playerHeight = $0 }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: model.speech.isActive)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 38, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 38)
                .fill(theme.background)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading(let label):
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.secondary)
                    ShimmerText("Getting the article from \(label)…",
                                font: Typography.font(size: 13, relativeTo: .caption1),
                                color: theme.foreground.opacity(0.6))
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                Spacer()
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn’t open this page", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { model.retry() }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        case .loaded(let article, let html):
            ReaderWebView(
                html: html,
                baseURL: article.url,
                model: model,
                settingsJSON: settings.webJSON,
                seek: model.speech.isActive,
                background: UIColor(theme.background)
            )
        }
    }
}

/// Floating read-aloud controls, styled like Little Dia's composer bar.
private struct PlayerBar: View {
    let speech: SpeechController
    let theme: ReaderTheme

    var body: some View {
        HStack(spacing: 4) {
            Button("Previous paragraph", systemImage: "backward.fill") { speech.skip(-1) }
                .frame(width: 36, height: 36)
            Button(speech.isPlaying ? "Pause" : "Play", systemImage: speech.isPlaying ? "pause.fill" : "play.fill") {
                speech.togglePlayPause()
            }
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(theme.background)
            .frame(width: 36, height: 36)
            .background(theme.action, in: Circle())
            Button("Next paragraph", systemImage: "forward.fill") { speech.skip(1) }
                .frame(width: 36, height: 36)
            Text("Tap a word to jump there")
                .font(Typography.font(size: 13, relativeTo: .footnote))
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            Button("Stop", systemImage: "xmark") { speech.stop() }
                .frame(width: 36, height: 36)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(theme.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(theme.background, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(theme.dashed.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
    }
}

/// A label with a lighter band sweeping across it (Little Dia's "thinking" state).
struct ShimmerText: View {
    let text: String
    let font: Font
    let color: Color

    private static let period: TimeInterval = 2.25
    private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.25, y: 0.1),
                                                endControlPoint: UnitPoint(x: 0.25, y: 1))

    init(_ text: String, font: Font, color: Color) {
        self.text = text
        self.font = font
        self.color = color
    }

    var body: some View {
        TimelineView(.animation) { context in
            let cycle = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.period) / Self.period
            let progress = Self.curve.value(at: min(max((cycle - 0.18) / 0.64, 0), 1))
            label
                .foregroundStyle(.clear)
                .overlay {
                    GeometryReader { geo in
                        let width = geo.size.width
                        LinearGradient(
                            stops: [
                                .init(color: color, location: 0),
                                .init(color: color, location: 0.30),
                                .init(color: color.opacity(0.45), location: 0.45),
                                .init(color: color.opacity(0.45), location: 0.55),
                                .init(color: color, location: 0.70),
                                .init(color: color, location: 1),
                            ],
                            startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: width * 3, height: geo.size.height)
                        .offset(x: -2 * width * (1 - progress))
                    }
                    .mask(label)
                }
        }
        .accessibilityLabel(text)
    }

    private var label: some View {
        Text(text).font(font).fixedSize()
    }
}

struct ReaderOptions: View {
    @Bindable var settings: ReaderSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Toggle("Bionic reading", isOn: $settings.bionic)
                .font(Typography.font(size: 17, weight: .semibold, relativeTo: .headline))

            TextSizeControl(size: $settings.fontSize)

            VStack(alignment: .leading, spacing: 8) {
                Text("Theme").font(Typography.font(size: 15, relativeTo: .subheadline))
                HStack(spacing: 12) {
                    ForEach(ReaderTheme.allCases) { theme in
                        ThemeSwatch(theme: theme, selected: settings.theme == theme) { settings.theme = theme }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Read-aloud speed").font(Typography.font(size: 15, relativeTo: .subheadline))
                HStack(spacing: 10) {
                    Image(systemName: "tortoise").font(.caption)
                    Slider(value: $settings.speechRate, in: ReaderSettings.rateRange, step: 0.02)
                    Image(systemName: "hare").font(.caption)
                }
            }
        }
        .padding(20)
        .frame(width: 300)
    }
}

private struct ThemeSwatch: View {
    let theme: ReaderTheme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    if theme == .auto {
                        Circle().fill(LinearGradient(colors: [.white, Color(uiColor: UIColor(hex: 0x111113))], startPoint: .topLeading, endPoint: .bottomTrailing))
                    } else {
                        Circle().fill(theme.background)
                    }
                    Text("Aa")
                        .font(Typography.font(size: 14, weight: .semibold, relativeTo: nil))
                        .foregroundStyle(theme == .auto ? Color.gray : theme.foreground)
                }
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 2.5 : 1))
                Text(theme.label).font(Typography.font(size: 11, relativeTo: .caption2)).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.label) theme")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Text size: small/large "A" around a slider, with the current size shown.
struct TextSizeControl: View {
    @Binding var size: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Text size")
                Spacer()
                Text("\(Int(size)) pt").monospacedDigit().foregroundStyle(.secondary)
            }
            .font(Typography.font(size: 15, relativeTo: .subheadline))
            HStack(spacing: 12) {
                stepButton("Smaller text", glyph: 13, delta: -1)
                Slider(value: $size, in: ReaderSettings.fontSizeRange, step: 1)
                    .accessibilityLabel("Text size")
                    .accessibilityValue("\(Int(size)) points")
                stepButton("Larger text", glyph: 22, delta: 1)
            }
        }
    }

    private func stepButton(_ label: String, glyph: CGFloat, delta: Double) -> some View {
        Button {
            size = min(ReaderSettings.fontSizeRange.upperBound, max(ReaderSettings.fontSizeRange.lowerBound, size + delta))
        } label: {
            Text("A")
                .font(Typography.font(size: glyph, weight: .medium, relativeTo: nil))
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
