import Foundation
import Observation
import SwiftUI
import UIKit

enum AppGroup {
    static let id = "group.com.jonasleupe.fixate"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

enum ReaderTheme: String, CaseIterable, Identifiable, Sendable {
    case auto, light, sepia, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .light: "Light"
        case .sepia: "Sepia"
        case .dark: "Dark"
        }
    }

    /// nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .auto: nil
        case .light, .sepia: .light
        case .dark: .dark
        }
    }

    /// Inner sheet (and the page behind the text) — Little Dia's white surface.
    var background: Color {
        switch self {
        case .auto: Self.dynamic(light: 0xFFFFFF, dark: 0x2C2C2E)
        case .light: Color(uiColor: UIColor(hex: 0xFFFFFF))
        case .sepia: Color(uiColor: UIColor(hex: 0xFBF6EC))
        case .dark: Color(uiColor: UIColor(hex: 0x2C2C2E))
        }
    }

    /// Outer sheet chrome around the inner sheet — Little Dia's #EDEDED.
    var chrome: Color {
        switch self {
        case .auto: Self.dynamic(light: 0xEDEDED, dark: 0x1C1C1E)
        case .light: Color(uiColor: UIColor(hex: 0xEDEDED))
        case .sepia: Color(uiColor: UIColor(hex: 0xEDE3D1))
        case .dark: Color(uiColor: UIColor(hex: 0x1C1C1E))
        }
    }

    /// Dashed content border #D6D6D6.
    var dashed: Color {
        switch self {
        case .auto: Self.dynamic(light: 0xD6D6D6, dark: 0x48484A)
        case .light: Color(uiColor: UIColor(hex: 0xD6D6D6))
        case .sepia: Color(uiColor: UIColor(hex: 0xD9CBB2))
        case .dark: Color(uiColor: UIColor(hex: 0x48484A))
        }
    }

    /// Toolbar icons #727272.
    var secondary: Color {
        switch self {
        case .auto: Self.dynamic(light: 0x727272, dark: 0xA1A1A6)
        case .light: Color(uiColor: UIColor(hex: 0x727272))
        case .sepia: Color(uiColor: UIColor(hex: 0x8A7863))
        case .dark: Color(uiColor: UIColor(hex: 0xA1A1A6))
        }
    }

    /// Filled action button #4C4C4C.
    var action: Color {
        switch self {
        case .auto: Self.dynamic(light: 0x4C4C4C, dark: 0xE5E5EA)
        case .light: Color(uiColor: UIColor(hex: 0x4C4C4C))
        case .sepia: Color(uiColor: UIColor(hex: 0x5A4632))
        case .dark: Color(uiColor: UIColor(hex: 0xE5E5EA))
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    var foreground: Color {
        switch self {
        case .auto: Self.dynamic(light: 0x252528, dark: 0xE8E8EA)
        case .light: Color(uiColor: UIColor(hex: 0x252528))
        case .sepia: Color(uiColor: UIColor(hex: 0x3A2E22))
        case .dark: Color(uiColor: UIColor(hex: 0xE8E8EA))
        }
    }
}

/// Reader preferences shared by the app, the share extension and (through
/// native messaging) the Safari extension, via the App Group defaults.
@MainActor
@Observable
final class ReaderSettings {
    static let shared = ReaderSettings()

    static let fontSizeRange: ClosedRange<Double> = 16...34
    /// Share of each word that gets the bold → medium gradient (fixed; no longer user-tunable).
    static let ratio = 0.5
    static let rateRange: ClosedRange<Double> = 0.38...0.62

    var bionic: Bool { didSet { store.set(bionic, forKey: Keys.bionic) } }
    var fontSize: Double { didSet { store.set(fontSize, forKey: Keys.fontSize) } }
    var theme: ReaderTheme { didSet { store.set(theme.rawValue, forKey: Keys.theme) } }
    var speechRate: Double { didSet { store.set(speechRate, forKey: Keys.rate) } }

    @ObservationIgnored private let store: UserDefaults

    private enum Keys {
        static let bionic = "bionic"
        static let fontSize = "fontSize"
        static let theme = "theme"
        static let rate = "speechRate"
    }

    private init() {
        store = AppGroup.defaults
        store.register(defaults: [Keys.bionic: true, Keys.fontSize: 24.0, Keys.theme: ReaderTheme.auto.rawValue, Keys.rate: 0.5])
        bionic = store.bool(forKey: Keys.bionic)
        fontSize = store.double(forKey: Keys.fontSize)
        theme = ReaderTheme(rawValue: store.string(forKey: Keys.theme) ?? "") ?? .auto
        speechRate = store.double(forKey: Keys.rate)
    }

    /// Settings as the reader page's JS expects them.
    var webJSON: String {
        let dict: [String: Any] = ["ratio": Self.ratio, "fontSize": fontSize, "enabled": bionic, "theme": theme.rawValue]
        let data = (try? JSONSerialization.data(withJSONObject: dict)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
