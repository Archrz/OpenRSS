import Foundation
import SearchSyntax

struct SearchResult {
    var article: Article
    var matched: Int
    var total: Int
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
