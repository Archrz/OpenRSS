import Foundation

struct SearchResult {
    var article: Article
    var matched: Int
    var total: Int
}

func normalizeForSearch(_ text: String) -> String {
    var result = ""
    result.reserveCapacity(text.utf8.count)
    var gap = false
    for character in text.lowercased().folding(options: .diacriticInsensitive, locale: nil) {
        if character.isLetter || character.isNumber || character == "-" {
            if gap && !result.isEmpty { result.append(" ") }
            gap = false
            result.append(character)
        } else {
            gap = true
        }
    }
    return result
}

func editDistance(_ a: String, _ b: String, limit: Int) -> Int? {
    let a = Array(a), b = Array(b)
    if abs(a.count - b.count) > limit { return nil }
    var previous = Array(0...b.count)
    var beforePrevious = previous
    for i in 1...max(a.count, 1) where i <= a.count {
        var current = [i] + Array(repeating: 0, count: b.count)
        for j in 1...max(b.count, 1) where j <= b.count {
            let cost = a[i - 1] == b[j - 1] ? 0 : 1
            current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                current[j] = min(current[j], beforePrevious[j - 2] + 1)
            }
        }
        beforePrevious = previous
        previous = current
    }
    let distance = previous[b.count]
    return distance <= limit ? distance : nil
}

private func term(_ text: String) -> String {
    normalizeForSearch(text).trimmingCharacters(in: CharacterSet(charactersIn: "- "))
}

func tokens(in query: String) -> [(text: String, quoted: Bool)] {
    query.matches(of: #/"([^"]+)"|([^\s,]+)/#).map {
        ($0.output.1.map(String.init) ?? String($0.output.2 ?? ""), $0.output.1 != nil)
    }
}

func keywords(in query: String) -> [String] {
    tokens(in: query).compactMap { token in
        if token.quoted {
            let word = term(token.text)
            return word.count > 1 ? word : nil
        }
        if token.text.hasPrefix("-") { return nil }
        let parts = token.text.split(separator: "+")
            .map { term(String($0)) }
            .filter { $0.count > 1 }
        return parts.isEmpty ? nil : parts.joined(separator: "+")
    }
}

func exclusions(in query: String) -> [String] {
    tokens(in: query).compactMap { token in
        guard !token.quoted, token.text.hasPrefix("-") else { return nil }
        let word = term(String(token.text.dropFirst()))
        return word.count > 1 ? word : nil
    }
}

extension Character {
    var isCJK: Bool {
        unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value)
                || (0x3400...0x9FFF).contains($0.value)
        }
    }
}

func rank(
    _ candidates: [(article: Article, text: String)], keywords: [String],
    excluding: [String] = [], scores: [Int64: Double] = [:], now: Date = Date()
) -> [SearchResult] {
    func adjusted(_ article: Article) -> Double {
        let days = max(now.timeIntervalSince(article.pubDate ?? .distantPast) / 86400, 0)
        return (scores[article.id] ?? 0) * (1 + 0.3 * exp(-days / 20))
    }
    let scored = candidates.enumerated().compactMap {
        offset, candidate -> (Int, SearchResult)? in
        let haystack = normalizeForSearch(candidate.text)
        let words = Set(haystack.split { $0 == " " || $0 == "-" })
        guard
            !excluding.contains(where: { word in
                word.contains("-") || word.contains(where: \.isCJK)
                    ? haystack.contains(word) : words.contains(Substring(word))
            })
        else { return nil }
        let matched = keywords.filter { keyword in
            keyword.split(separator: "+").allSatisfy { haystack.contains($0) }
        }.count
        guard matched > 0 else { return nil }
        return (
            offset,
            SearchResult(
                article: candidate.article, matched: matched,
                total: keywords.count)
        )
    }
    return
        scored
        .sorted { a, b in
            if a.1.matched != b.1.matched { return a.1.matched > b.1.matched }
            let (x, y) = (adjusted(a.1.article), adjusted(b.1.article))
            return x != y ? x < y : a.0 < b.0
        }
        .map(\.1)
}

func fuzzyMatches(_ query: String, _ title: String) -> Bool {
    var rest = title.lowercased()[...]
    for character in query.lowercased() where !character.isWhitespace {
        guard let found = rest.firstIndex(of: character) else { return false }
        rest = rest[rest.index(after: found)...]
    }
    return true
}
