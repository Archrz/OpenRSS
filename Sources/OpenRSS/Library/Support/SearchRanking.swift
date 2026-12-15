import Foundation

struct SearchResult {
    var article: Article
    var matched: Int
    var total: Int
}

func normalizeForSearch(_ text: String) -> String {
    text.lowercased()
        .replacingOccurrences(
            of: #"[^\p{L}\p{N}\s-]+|\s+"#, with: " ",
            options: .regularExpression
        )
        .trimmingCharacters(in: .whitespaces)
}

func keywords(in query: String) -> [String] {
    query.matches(of: #/"([^"]+)"|([^\s,]+)/#).compactMap { match in
        let word = normalizeForSearch(
            String(match.output.1 ?? match.output.2 ?? ""))
        return word.count > 1 ? word : nil
    }
}

func rank(_ candidates: [(article: Article, text: String)], keywords: [String])
    -> [SearchResult]
{
    let scored = candidates.enumerated().compactMap {
        offset, candidate -> (Int, SearchResult)? in
        let haystack = normalizeForSearch(candidate.text)
        let matched = keywords.filter { haystack.contains($0) }.count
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
        .sorted { ($0.1.matched, $1.0) > ($1.1.matched, $0.0) }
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
