import CoreText
import SwiftUI
import UIKit

/// Inter everywhere: SwiftUI/UIKit via a process-registered variable font, and
/// web views via an embedded @font-face (WebKit's content process can't see
/// fonts registered in our process).
enum Typography {
    static let family = "Inter"
    /// Family name used inside web content, distinct from any "Inter" a page may define.
    static let webFamily = "Fixate Inter"

    /// The fixation gradient: bold → semibold → medium, then regular.
    static let gradient: [Font.Weight] = [.bold, .semibold, .medium]

    private static let registration: Void = {
        guard let url = Bundle.main.url(forResource: "Inter", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func register() { _ = registration }

    static func uiFont(size: CGFloat, weight: UIFont.Weight = .regular, relativeTo style: UIFont.TextStyle? = nil) -> UIFont {
        register()
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            .traits: [UIFontDescriptor.TraitKey.weight: weight],
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        guard let style else { return font }
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
    }

    static func font(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: UIFont.TextStyle? = .body) -> Font {
        Font(uiFont(size: size, weight: weight.uiWeight, relativeTo: style))
    }

    /// Inter for navigation bar titles (UIKit-drawn, so SwiftUI's font environment doesn't reach them).
    @MainActor
    static func styleNavigationBars() {
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: uiFont(size: 17, weight: .semibold, relativeTo: .headline)]
        bar.largeTitleTextAttributes = [.font: uiFont(size: 34, weight: .bold, relativeTo: .largeTitle)]
    }

    /// `@font-face` rule with the font inlined, built once.
    static let webFontFace: String = {
        guard let url = Bundle.main.url(forResource: "Inter", withExtension: "ttf"),
              let data = try? Data(contentsOf: url)
        else { return "" }
        return """
        @font-face{font-family:"\(webFamily)";src:url(data:font/ttf;base64,\(data.base64EncodedString())) format("truetype");font-weight:100 900;font-style:normal;font-display:block}
        """
    }()
}

extension Font.Weight {
    var uiWeight: UIFont.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .regular
        }
    }
}

extension View {
    /// Default text style for a screen: Inter body that scales with Dynamic Type.
    func interBody(size: CGFloat = 17) -> some View {
        font(Typography.font(size: size))
    }
}
