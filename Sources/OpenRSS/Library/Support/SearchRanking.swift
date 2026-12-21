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

private func term(_ text: String) -> String {
    normalizeForSearch(text).trimmingCharacters(in: CharacterSet(charactersIn: "- "))
}

private func tokens(in query: String) -> [(text: String, quoted: Bool)] {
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

func rank(
    _ candidates: [(article: Article, text: String)], keywords: [String],
    excluding: [String] = []
) -> [SearchResult] {
    let scored = candidates.enumerated().compactMap {
        offset, candidate -> (Int, SearchResult)? in
        let haystack = normalizeForSearch(candidate.text)
        guard !excluding.contains(where: haystack.contains) else { return nil }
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
