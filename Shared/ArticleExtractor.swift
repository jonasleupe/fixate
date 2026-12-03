import Foundation
import WebKit

/// What arrived through the share sheet (or was typed into the app).
enum ShareInput: Sendable, Equatable {
    /// Safari ran our preprocessing JS: the live DOM as the user sees it.
    case page(url: URL?, title: String?, html: String)
    /// Any app that shared a link.
    case url(URL)
    /// Plain text; may contain a link.
    case text(String)

    var url: URL? {
        switch self {
        case .page(let url, _, _): url
        case .url(let url): url
        case .text: nil
        }
    }
}

struct Article: Sendable, Equatable {
    var title: String
    var byline: String
    var siteName: String
    var content: String
    var length: Int
    var lang: String
    var url: URL?
    /// A short social post (e.g. on X), shown as body text with no headline.
    var isPost = false

    var host: String {
        guard let host = url?.host() else { return "" }
        let parts = host.split(separator: ".")
        // en.wikipedia.org → wikipedia.org; keep two-part hosts and country domains like bbc.co.uk.
        if parts.count > 2, parts[parts.count - 2].count > 3 { return parts.suffix(2).joined(separator: ".") }
        return host.replacingOccurrences(of: "www.", with: "")
    }
    var displaySite: String { !siteName.isEmpty && siteName.count <= 24 ? siteName : host }
    var minutes: Int { max(1, Int((Double(length) / 5.0 / 230.0).rounded())) }
}

enum ExtractionError: LocalizedError {
    case notHTML(String)
    case noArticle
    case badResponse(Int)

    var errorDescription: String? {
        switch self {
        case .notHTML(let type): "This link points to \(type), not a web page."
        case .noArticle: "Couldn’t find readable article text on this page."
        case .badResponse(let code): "The site answered with HTTP \(code)."
        }
    }
}

/// Turns a page into a clean article using Mozilla Readability inside an
/// offscreen WKWebView. Raw HTML is parsed with DOMParser, so the page's own
/// scripts never run during extraction.
@MainActor
final class ArticleExtractor {
    private var parser: WKWebView?
    private let waiter = NavigationWaiter()

    static let safariUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"

    func extract(_ input: ShareInput) async throws -> Article {
        switch input {
        case .page(let url, let title, let html):
            if let article = try await parse(html: html, url: url), article.isPost || article.length > 300 {
                return await completePost(article)
            }
            if let url { return try await extract(.url(url)) }
            if let title { return Self.plainArticle(text: title, url: nil) }
            throw ExtractionError.noArticle

        case .url(let url):
            let html = try await fetch(url)
            if let article = try await parse(html: html.text, url: html.finalURL), article.isPost || article.length > 400 {
                return await completePost(article)
            }
            // Client-rendered sites ship an empty shell: let WebKit run it, then retry.
            let rendered = try await render(url)
            if let article = try await parse(html: rendered, url: url) { return article }
            throw ExtractionError.noArticle

        case .text(let text):
            if let url = Self.firstURL(in: text) { return try await extract(.url(url)) }
            return Self.plainArticle(text: text, url: nil)
        }
    }

    // MARK: - X long posts

    /// X only gives logged-out visitors the first ~280 characters of long posts
    /// (text ends in "…"). When that happens, ask FxTwitter's public API — an
    /// open-source X mirror — for the full text. Only the post's URL is sent.
    private func completePost(_ article: Article) async -> Article {
        guard article.isPost, article.content.hasSuffix("…</p>"), let url = article.url,
              let id = url.pathComponents.drop(while: { $0 != "status" && $0 != "statuses" }).dropFirst().first,
              id.allSatisfy(\.isNumber),
              let api = URL(string: "https://api.fxtwitter.com/status/\(id)")
        else { return article }
        do {
            var request = URLRequest(url: api, timeoutInterval: 12)
            request.setValue("Fixate/1.0 (iOS reader)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tweet = root["tweet"] as? [String: Any],
                  let text = tweet["text"] as? String,
                  text.count > article.length - 2
            else { return article }
            var full = Self.plainArticle(text: text, url: url)
            full.isPost = true
            full.siteName = article.siteName
            full.lang = (tweet["lang"] as? String) ?? article.lang
            full.byline = article.byline
            if let author = tweet["author"] as? [String: Any],
               let name = author["name"] as? String, let handle = author["screen_name"] as? String {
                var parts = ["\(name) (@\(handle))"]
                if let ts = tweet["created_timestamp"] as? Double {
                    parts.append(Date(timeIntervalSince1970: ts).formatted(.dateTime.day().month(.abbreviated).year()))
                }
                full.byline = parts.joined(separator: " · ")
            }
            return full
        } catch {
            return article
        }
    }

    // MARK: - Readability

    private func parse(html: String, url: URL?) async throws -> Article? {
        let webView = try await parserWebView()
        let json = try await webView.callAsyncJavaScript(
            "const r = FixateExtract.parse(html, url); return r ? JSON.stringify(r) : null;",
            arguments: ["html": html, "url": url?.absoluteString ?? ""],
            contentWorld: .page
        ) as? String
        guard let json, let data = json.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return Article(
            title: (obj["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            byline: (obj["byline"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            siteName: obj["siteName"] as? String ?? "",
            content: obj["content"] as? String ?? "",
            length: obj["length"] as? Int ?? 0,
            lang: obj["lang"] as? String ?? "",
            url: url,
            isPost: obj["isPost"] as? Bool ?? false
        )
    }

    private func parserWebView() async throws -> WKWebView {
        if let parser { return parser }
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        for name in ["Readability", "extract"] {
            controller.addUserScript(WKUserScript(
                source: try WebAssets.text(name, "js"),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
        }
        config.userContentController = controller
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 800), configuration: config)
        webView.navigationDelegate = waiter
        webView.loadHTMLString("<!doctype html><html><head></head><body></body></html>", baseURL: nil)
        try await waiter.waitForLoad(timeout: 10)
        parser = webView
        return webView
    }

    // MARK: - Fetching

    private struct FetchedHTML { let text: String; let finalURL: URL }

    private func fetch(_ url: URL) async throws -> FetchedHTML {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(Self.safariUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue(Locale.preferredLanguages.prefix(3).joined(separator: ", "), forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ExtractionError.noArticle }
        guard (200..<400).contains(http.statusCode) else { throw ExtractionError.badResponse(http.statusCode) }
        if let mime = http.mimeType, !mime.contains("html"), !mime.contains("xml"), mime != "text/plain" {
            throw ExtractionError.notHTML(mime)
        }
        var encoding = String.Encoding.utf8
        if let name = http.textEncodingName {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId {
                encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
            }
        }
        let text = String(data: data, encoding: encoding)
            ?? String(data: data, encoding: .utf8)
            ?? String(decoding: data, as: UTF8.self)
        return FetchedHTML(text: text, finalURL: http.url ?? url)
    }

    /// Loads the page for real so JavaScript-rendered content appears.
    private func render(_ url: URL) async throws -> String {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 900), configuration: config)
        webView.customUserAgent = Self.safariUserAgent
        let waiter = NavigationWaiter()
        webView.navigationDelegate = waiter
        webView.load(URLRequest(url: url))
        try? await waiter.waitForLoad(timeout: 15)
        try? await Task.sleep(for: .seconds(1.5))
        let html = try await webView.evaluateJavaScript("document.documentElement.outerHTML") as? String
        webView.stopLoading()
        return html ?? ""
    }

    // MARK: - Helpers

    nonisolated static func firstURL(in text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        return detector?.firstMatch(in: text, range: range)?.url.flatMap { url in
            ["http", "https"].contains(url.scheme?.lowercased() ?? "") ? url : nil
        }
    }

    nonisolated static func plainArticle(text: String, url: URL?) -> Article {
        let paragraphs = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { "<p>\(escape($0))</p>" }
            .joined(separator: "\n")
        return Article(title: "", byline: "", siteName: "", content: paragraphs, length: text.count, lang: "", url: url)
    }

    nonisolated static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

/// Awaitable WKNavigationDelegate for a single load at a time.
@MainActor
final class NavigationWaiter: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Error>?

    func waitForLoad(timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            continuation = cont
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                self?.finish(URLError(.timedOut))
            }
        }
    }

    private func finish(_ error: Error?) {
        guard let cont = continuation else { return }
        continuation = nil
        if let error { cont.resume(throwing: error) } else { cont.resume() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(nil) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
}

enum WebAssets {
    static func text(_ name: String, _ ext: String) throws -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).\(ext)"])
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
