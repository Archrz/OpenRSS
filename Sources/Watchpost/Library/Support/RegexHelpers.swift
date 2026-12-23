import Foundation

extension NSRegularExpression {
    func found(in text: String, anchored: Bool = false) -> Bool {
        firstMatch(
            in: text, options: anchored ? [.anchored] : [],
            range: NSRange(text.startIndex..., in: text)) != nil
    }

    func ranges(in text: String) -> [Range<String.Index>] {
        matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }

    func split(_ text: String) -> [String] {
        var parts: [String] = []
        var from = text.startIndex
        for range in ranges(in: text) {
            if from < range.lowerBound { parts.append(String(text[from..<range.lowerBound])) }
            from = range.upperBound
        }
        if from < text.endIndex { parts.append(String(text[from...])) }
        return parts
    }

    func captures(in text: String) -> [String] {
        matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    func count(in text: String) -> Int {
        numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    func replace(in text: String, with template: String = "") -> String {
        stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
