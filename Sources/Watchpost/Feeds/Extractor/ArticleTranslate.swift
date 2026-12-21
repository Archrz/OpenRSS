import Foundation
import NaturalLanguage

enum ArticleTranslate {
    private static let block =
        #/(?s)<(p|h[1-6]|li|figcaption|blockquote)\b((?:[^>"']|"[^"]*"|'[^']*')*)>((?:(?!<(?:p|h[1-6]|li|ul|ol|blockquote|figure|table|pre)\b).)*?)</\1>/#

    static func blocks(in html: String) -> [String] {
        html.matches(of: block).map { String($0.output.3).plainText }
    }

    static func apply(_ translations: [String], to html: String) -> String {
        var index = 0
        return html.replacing(block) { match in
            defer { index += 1 }
            guard index < translations.count, !translations[index].isEmpty
            else { return String(match.output.0) }
            let tag = match.output.1
            return
                "<\(tag)\(match.output.2)>\(translations[index].htmlEscaped)</\(tag)>"
        }
    }

    static func isLikelyEnglish(_ text: String) -> Bool {
        let sample = String(text.prefix(600))
        return NLLanguageRecognizer.dominantLanguage(for: sample) == .english
    }
}
