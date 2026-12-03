import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Principal class of the share extension: reads what was shared, then shows
/// the bionic reader inside the share sheet.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        Typography.register()
        Typography.styleNavigationBars()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let input = await ShareInputLoader.load(from: extensionContext) ?? .text("")
            install(ReaderScreen(model: ReaderModel(input: input)) { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            })
        }
    }

    private func install(_ root: some View) {
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
    }
}

enum ShareInputLoader {
    /// Prefers Safari's preprocessed DOM, then a shared URL, then text.
    @MainActor
    static func load(from context: NSExtensionContext?) async -> ShareInput? {
        let providers = (context?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            if let page = await provider.loadSendable(UTType.propertyList.identifier, transform: pageInput) {
                return page
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = await provider.loadSendable(UTType.url.identifier, transform: { $0 as? URL }),
               ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                return .url(url)
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = await provider.loadSendable(UTType.plainText.identifier, transform: { $0 as? String }) {
                return .text(text)
            }
        }
        return nil
    }

    private static func pageInput(_ item: NSSecureCoding?) -> ShareInput? {
        guard let dict = item as? NSDictionary,
              let results = dict[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any],
              let html = results["html"] as? String, !html.isEmpty
        else { return nil }
        let url = (results["url"] as? String).flatMap(URL.init(string:))
        return .page(url: url, title: results["title"] as? String, html: html)
    }
}

private extension NSItemProvider {
    /// Converts the loaded item inside the completion handler so only a
    /// Sendable value crosses back to the main actor.
    @MainActor func loadSendable<T: Sendable>(_ type: String, transform: @escaping @Sendable (NSSecureCoding?) -> T?) async -> T? {
        await withCheckedContinuation { cont in
            loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                cont.resume(returning: transform(item))
            }
        }
    }
}
