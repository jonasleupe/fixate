import Foundation
import SafariServices

/// Native side of the Safari extension: lets the popup read and write the
/// same reader settings the app and share extension use (App Group).
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private static let groupID = "group.com.jonasleupe.fixate"

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let defaults = UserDefaults(suiteName: Self.groupID) ?? .standard
        defaults.register(defaults: ["bionic": true, "fontSize": 24.0, "theme": "auto"])

        if message["type"] as? String == "set" {
            if let size = message["fontSize"] as? Double { defaults.set(min(max(size.rounded(), 16), 34), forKey: "fontSize") }
            if let theme = message["theme"] as? String, ["auto", "light", "sepia", "dark"].contains(theme) {
                defaults.set(theme, forKey: "theme")
            }
            if let bionic = message["bionic"] as? Bool { defaults.set(bionic, forKey: "bionic") }
        }

        let reply: [String: Any] = [
            "fontSize": defaults.double(forKey: "fontSize"),
            "theme": defaults.string(forKey: "theme") ?? "auto",
            "bionic": defaults.bool(forKey: "bionic"),
        ]
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
