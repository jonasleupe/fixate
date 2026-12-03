import Foundation
import Observation
import WebKit

@MainActor
@Observable
final class ReaderModel: Identifiable {
    enum State {
        case loading(String)
        case loaded(Article, html: String)
        case failed(String)
    }

    let id = UUID()
    private(set) var state: State
    private(set) var backStack: [ShareInput] = []
    let speech = SpeechController()
    @ObservationIgnored let bridge = ReaderBridge()

    @ObservationIgnored private var input: ShareInput
    @ObservationIgnored private let extractor = ArticleExtractor()
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(input: ShareInput) {
        self.input = input
        self.state = .loading(Self.label(for: input))
        speech.onWord = { [weak bridge] index in bridge?.highlight(index) }
    }

    var article: Article? {
        if case .loaded(let article, _) = state { return article }
        return nil
    }

    var canGoBack: Bool { !backStack.isEmpty }

    func start() {
        guard loadTask == nil else { return }
        load(input)
    }

    func retry() { load(input) }

    func follow(_ url: URL) {
        backStack.append(input)
        load(.url(url))
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        load(previous)
    }

    private func load(_ newInput: ShareInput) {
        input = newInput
        speech.stop()
        speech.blocks = []
        state = .loading(Self.label(for: newInput))
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let article = try await extractor.extract(newInput)
                guard !Task.isCancelled else { return }
                state = .loaded(article, html: ReaderPage.html(for: article, settingsJSON: ReaderSettings.shared.webJSON))
                speech.language = article.lang
                #if DEBUG
                print("[Fixate] loaded \"\(article.title)\" chars=\(article.length) lang=\(article.lang) site=\(article.siteName)")
                #endif
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.localizedDescription)
                #if DEBUG
                print("[Fixate] failed: \(error)")
                #endif
            }
        }
    }

    /// Called by the web view once the page has wrapped its words.
    func pageReady(blocks: [SpeechBlock]) {
        speech.blocks = blocks
        #if DEBUG
        print("[Fixate] page ready: \(blocks.count) speech blocks, \(blocks.reduce(0) { $0 + $1.starts.count }) words")
        #endif
    }

    private static func label(for input: ShareInput) -> String {
        input.url?.host()?.replacingOccurrences(of: "www.", with: "") ?? "your text"
    }
}

/// Thin handle native code uses to talk to the reader page.
@MainActor
final class ReaderBridge {
    weak var webView: WKWebView?

    func highlight(_ index: Int) {
        webView?.evaluateJavaScript("FixateReader.highlight(\(index))")
    }

    func update(settingsJSON: String) {
        webView?.evaluateJavaScript("window.FixateReader && FixateReader.update(\(settingsJSON))")
    }

    func setSeek(_ on: Bool) {
        webView?.evaluateJavaScript("window.FixateReader && FixateReader.setSeek(\(on))")
    }
}

enum ReaderPage {
    static func html(for article: Article, settingsJSON: String) -> String {
        let css = (try? WebAssets.text("reader", "css")) ?? ""
        let core = (try? WebAssets.text("fixate", "js")) ?? ""
        let glue = (try? WebAssets.text("reader", "js")) ?? ""
        let e = ArticleExtractor.escape

        let site = article.displaySite
        var source = site
        var meta: [String] = []
        if article.isPost {
            source = [site, article.byline].filter { !$0.isEmpty }.joined(separator: ", ")
        } else {
            if !article.byline.isEmpty { meta.append("<span>\(e(article.byline))</span>") }
            meta.append("<span>\(article.minutes) min read</span>")
        }
        let theme = (try? JSONSerialization.jsonObject(with: Data(settingsJSON.utf8)) as? [String: Any])?["theme"] as? String ?? "auto"
        let lang = article.lang.isEmpty ? "" : " lang=\"\(e(article.lang))\""

        return """
        <!doctype html>
        <html data-theme="\(theme)"\(lang)>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <style>\(Typography.webFontFace)</style>
        <style>\(css)</style>
        <script>window.__FIXATE__ = \(settingsJSON);</script>
        </head>
        <body>
        <main>
          <header class="fx-header">
            \(source.isEmpty ? "" : "<div class=\"fx-site\" data-fixate-skip>Source: \(e(source))</div>")
            \(article.title.isEmpty ? "" : "<h1 class=\"fx-title\(article.title.count > 110 ? " fx-title-long" : "")\">\(e(article.title))</h1>")
            \(meta.isEmpty ? "" : "<div class=\"fx-meta\" data-fixate-skip>\(meta.joined())</div>")
          </header>
          <article id="content">\(article.content)</article>
        </main>
        <script>\(core)</script>
        <script>\(glue)</script>
        </body>
        </html>
        """
    }
}
