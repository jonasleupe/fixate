import SwiftUI
import UIKit

/// Native mirror of fixate.js, used for previews in SwiftUI.
enum Bionic {
    static func boldLength(_ count: Int, ratio: Double) -> Int {
        if count <= 1 { return count }
        if count <= 3 { return max(1, Int((Double(count) * ratio + 0.25).rounded(.down))) }
        return min(count, Int((Double(count) * ratio).rounded(.up)))
    }

    /// Weight step (0–2 → bold…medium) for each of the first `k` characters.
    static func steps(_ k: Int) -> [Int] {
        (0..<k).map { $0 * Typography.gradient.count / k }
    }

    static func attributed(_ text: String, ratio: Double, enabled: Bool = true, size: CGFloat = 17,
                           relativeTo style: UIFont.TextStyle? = .body) -> AttributedString {
        let regular = Typography.font(size: size, relativeTo: style)
        func run(_ s: String, _ font: Font) -> AttributedString {
            var a = AttributedString(s)
            a.font = font
            return a
        }
        guard enabled else { return run(text, regular) }

        var result = AttributedString()
        var word = ""

        func flush() {
            guard !word.isEmpty else { return }
            let chars = Array(word)
            let k = boldLength(chars.count, ratio: ratio)
            let levels = steps(k)
            var i = 0
            while i < k {
                var j = i
                while j < k && levels[j] == levels[i] { j += 1 }
                result += run(String(chars[i..<j]), Typography.font(size: size, weight: Typography.gradient[levels[i]], relativeTo: style))
                i = j
            }
            if k < chars.count { result += run(String(chars[k...]), regular) }
            word = ""
        }

        for ch in text {
            if ch.isLetter || ch.isNumber || (!word.isEmpty && (ch == "'" || ch == "’" || ch == "-")) {
                word.append(ch)
            } else {
                flush()
                result += run(String(ch), regular)
            }
        }
        flush()
        return result
    }
}
