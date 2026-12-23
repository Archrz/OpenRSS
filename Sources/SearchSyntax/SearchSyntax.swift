import Foundation

public func normalizeForSearch(_ text: String) -> String {
    var result = ""
    result.reserveCapacity(text.utf8.count)
    var gap = false
    for character in text.lowercased().folding(
        options: .diacriticInsensitive, locale: nil)
    {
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

extension Character {
    public var isCJK: Bool {
        unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value)
                || (0x3400...0x9FFF).contains($0.value)
        }
    }
}

public func tokens(in query: String) -> [(text: String, quoted: Bool)] {
    query.matches(of: #/"([^"]+)"|([^\s,]+)/#).map {
        ($0.output.1.map(String.init) ?? String($0.output.2 ?? ""), $0.output.1 != nil)
    }
}

public func keywords(in query: String) -> [String] { SearchQuery(query).keywords }

public func exclusions(in query: String) -> [String] { SearchQuery(query).exclusions }

private func term(_ text: String) -> String {
    normalizeForSearch(text).trimmingCharacters(in: CharacterSet(charactersIn: "- "))
}

public struct SearchQuery {
    public private(set) var keywords: [String] = []
    public private(set) var exclusions: [String] = []
    public private(set) var feed: String?
    public private(set) var author: String?
    public private(set) var site: String?
    public private(set) var title: String?
    public private(set) var after: String?
    public private(set) var before: String?
    public private(set) var unread: Bool?
    public private(set) var starred = false
    public private(set) var rest: String
    public private(set) var operatorText = ""

    public init(_ text: String, now: Date = Date()) {
        rest = text
        let found = text.matches(of: #/(?i)\b(feed|author|site|title|after|before|is):("[^"]+"|[^\s,]+)/#)
        var ranges: [Range<String.Index>] = []
        for match in found {
            let value = match.output.2.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let recognized: Bool
            switch match.output.1.lowercased() {
            case "feed":
                feed = value
                recognized = !value.isEmpty
            case "author":
                author = value
                recognized = !value.isEmpty
            case "site":
                site = value.lowercased().replacingOccurrences(of: "www.", with: "")
                recognized = !value.isEmpty
            case "title":
                title = value
                recognized = !value.isEmpty
            case "after":
                after = Self.date(value, now: now)
                recognized = after != nil
            case "before":
                before = Self.date(value, now: now)
                recognized = before != nil
            default:
                switch value.lowercased() {
                case "unread": unread = true
                case "read": unread = false
                case "starred": starred = true
                default: continue
                }
                recognized = true
            }
            if recognized { ranges.append(match.range) }
        }
        for range in ranges.reversed() { rest.removeSubrange(range) }
        operatorText = ranges.map { String(text[$0]) }.joined(separator: " ")
        for token in tokens(in: rest) {
            if token.quoted {
                let word = term(token.text)
                if word.count > 1 { keywords.append(word) }
            } else if token.text.hasPrefix("-") {
                let word = term(String(token.text.dropFirst()))
                if word.count > 1 { exclusions.append(word) }
            } else {
                let parts = token.text.split(separator: "+")
                    .map { term(String($0)) }.filter { $0.count > 1 }
                if !parts.isEmpty { keywords.append(parts.joined(separator: "+")) }
            }
        }
    }

    private static func date(_ value: String, now: Date) -> String? {
        if let days = Int(value.dropLast()), value.hasSuffix("d") {
            return ISO8601DateFormatter().string(
                from: now.addingTimeInterval(-Double(days) * 86400))
        }
        return value.wholeMatch(of: #/\d{4}-\d{2}-\d{2}.*/#) == nil ? nil : value
    }

    public var match: String? {
        let latin = keywords.filter { !$0.contains(where: \.isCJK) }
        guard !latin.isEmpty else { return nil }
        func quoted(_ word: String) -> String {
            "\"" + word.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return "("
            + latin.map {
                "(" + $0.split(separator: "+").map { quoted(String($0)) + "*" }
                    .joined(separator: " AND ") + ")"
            }.joined(separator: " OR ") + ")"
            + exclusions.map { " NOT " + quoted($0) }.joined()
    }

    public var conditions: (sql: String, args: [String]) {
        var sql = ""
        var args: [String] = []
        if let feed {
            sql += " AND (f.title LIKE ? OR f.custom_title LIKE ?)"
            args += ["%\(feed)%", "%\(feed)%"]
        }
        if let author {
            sql += " AND a.author LIKE ?"
            args.append("%\(author)%")
        }
        if let site {
            sql += " AND (a.link LIKE ? OR a.link LIKE ?)"
            args += ["%://\(site)/%", "%.\(site)/%"]
        }
        if let title {
            sql += " AND a.title LIKE ?"
            args.append("%\(title)%")
        }
        if let after {
            sql += " AND a.pub_date >= ?"
            args.append(after)
        }
        if let before {
            sql += " AND a.pub_date <> '' AND a.pub_date < ?"
            args.append(before)
        }
        if let unread { sql += unread ? " AND a.read = 0" : " AND a.read = 1" }
        if starred { sql += " AND a.starred = 1" }
        return (sql, args)
    }

    public var isEmpty: Bool { keywords.isEmpty && conditions.sql.isEmpty }
}

public func editDistance(_ a: String, _ b: String, limit: Int) -> Int? {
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

public func closestTerm(
    to word: String, exists: (String) -> Bool,
    candidates: (String, ClosedRange<Int>) -> [(term: String, docs: Int)]
) -> String? {
    guard !exists(word) else { return nil }
    let limit = word.count >= 7 ? 2 : 1
    return candidates(String(word.prefix(1)), (word.count - limit)...(word.count + limit))
        .compactMap { candidate -> (String, Int, Int)? in
            editDistance(word, candidate.term, limit: limit).map {
                (candidate.term, $0, candidate.docs)
            }
        }
        .min { ($0.1, -$0.2) < ($1.1, -$1.2) }?.0
}

extension SearchQuery {
    public func corrected(closest: (String) -> String?) -> String? {
        var changed = false
        let fixed = tokens(in: rest).map { token -> String in
            guard !token.quoted, !token.text.hasPrefix("-") else {
                return token.quoted ? "\"\(token.text)\"" : token.text
            }
            return token.text.split(separator: "+", omittingEmptySubsequences: false).map {
                part -> String in
                let word = normalizeForSearch(String(part))
                guard word.count >= 4, !word.contains(where: \.isCJK),
                    let best = closest(word)
                else { return String(part) }
                changed = true
                return best
            }.joined(separator: "+")
        }
        return changed
            ? (fixed + [operatorText]).filter { !$0.isEmpty }.joined(separator: " ") : nil
    }
}
