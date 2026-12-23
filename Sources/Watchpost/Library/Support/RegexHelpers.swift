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

    func replace(in buffer: NSMutableString, with template: String = "") {
        replaceMatches(
            in: buffer, range: NSRange(location: 0, length: buffer.length), withTemplate: template)
    }
}

extension String {
    func containsIgnoringASCIICase(_ needle: String) -> Bool {
        func fold(_ byte: UInt8) -> UInt8 { byte >= 65 && byte <= 90 ? byte + 32 : byte }
        let wanted = needle.utf8.map(fold)
        guard let first = wanted.first else { return true }
        var copy = self
        return copy.withUTF8 { bytes in
            guard bytes.count >= wanted.count else { return false }
            for start in 0...(bytes.count - wanted.count) where fold(bytes[start]) == first {
                if wanted.indices.allSatisfy({ fold(bytes[start + $0]) == wanted[$0] }) { return true }
            }
            return false
        }
    }
}
