import SwiftUI
import WebKit

struct ReaderWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL?
    let model: ReaderModel
    let settingsJSON: String
    let seek: Bool
    let background: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(WeakMessageHandler(context.coordinator), name: "fixate")
        config.allowsInlineMediaPlayback = true
        config.dataDetectorTypes = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        webView.allowsLinkPreview = false
        model.bridge.webView = webView
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let c = context.coordinator
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        if c.loadedHTML != html {
            c.loadedHTML = html
            c.appliedSettings = settingsJSON
            webView.loadHTMLString(html, baseURL: baseURL)
        } else if c.appliedSettings != settingsJSON {
            c.appliedSettings = settingsJSON
            model.bridge.update(settingsJSON: settingsJSON)
        }
        if c.seek != seek {
            c.seek = seek
            model.bridge.setSeek(seek)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let model: ReaderModel
        var loadedHTML: String?
        var appliedSettings: String?
        var seek = false

        init(model: ReaderModel) { self.model = model }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "ready":
                let blocks = (body["blocks"] as? [[String: Any]] ?? []).compactMap(SpeechBlock.init(json:))
                model.pageReady(blocks: blocks)
                if seek { model.bridge.setSeek(true) }
            case "seek":
                if let index = (body["index"] as? NSNumber)?.intValue { model.speech.play(fromWord: index) }
            default:
                break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
            // Same-document anchors scroll in place.
            if url.fragment != nil, let current = webView.url,
               url.absoluteString.components(separatedBy: "#").first == current.absoluteString.components(separatedBy: "#").first {
                return .allow
            }
            if ["http", "https"].contains(url.scheme?.lowercased() ?? "") { model.follow(url) }
            return .cancel
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                model.follow(url)
            }
            return nil
        }
    }
}

/// Breaks the WKUserContentController → handler retain cycle.
@MainActor
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
