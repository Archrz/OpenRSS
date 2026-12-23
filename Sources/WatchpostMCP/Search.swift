import Foundation
import SQLite3
import SearchSyntax

func keywordClause(_ parsed: SearchQuery) -> (sql: String, args: [String]) {
    var parts: [String] = []
    var args: [String] = []
    if let match = parsed.match {
        parts.append(
            "a.id IN (SELECT rowid FROM articles_fts WHERE articles_fts MATCH ?)"
        )
        args.append(match)
    }
    for word in parsed.keywords where word.contains(where: \.isCJK) {
        let part =
            word.split(separator: "+").first { $0.contains(where: \.isCJK) }
            ?? ""
        parts.append("(a.title LIKE ? OR a.summary LIKE ? OR a.content LIKE ?)")
        args += Array(repeating: "%\(part)%", count: 3)
    }
    return parts.isEmpty
        ? ("", []) : (" AND (" + parts.joined(separator: " OR ") + ")", args)
}

func corrected(_ input: String) -> String? {
    _ = query(
        "CREATE VIRTUAL TABLE IF NOT EXISTS temp.vocab USING fts5vocab(main, 'articles_fts', 'row')",
        []
    ) { _ in }
    return SearchQuery(input).corrected { word in
        closestTerm(
            to: word,
            exists: { word in
                var found = false
                _ = query(
                    "SELECT 1 FROM temp.vocab WHERE term >= ? AND term < ? LIMIT 1",
                    [word, word + "\u{10FFFF}"]
                ) { _ in found = true }
                return found
            },
            candidates: { first, lengths in
                var rows: [(term: String, docs: Int)] = []
                _ = query(
                    "SELECT term, doc FROM temp.vocab WHERE substr(term, 1, 1) = ? AND length(term) BETWEEN ? AND ?",
                    [first, lengths.lowerBound, lengths.upperBound]
                ) {
                    rows.append((text($0, 0), Int(sqlite3_column_int64($0, 1))))
                }
                return rows
            })
    }
}

func search(_ args: [String: Any]) -> Any {
    let original = args["query"] as? String ?? ""
    let parsed = SearchQuery(original)
    let limit = min(max(args["limit"] as? Int ?? 10, 1), 50)
    let offset = max(args["offset"] as? Int ?? 0, 0)
    let length = min(max(args["snippet_words"] as? Int ?? 24, 8), 64)
    let extra = parsed.conditions
    let clause = keywordClause(parsed)
    let ranked =
        parsed.match != nil && args["sort"] as? String != "newest"
        && !parsed.keywords.contains { $0.contains(where: \.isCJK) }
    let terms = parsed.keywords.flatMap {
        $0.split(separator: "+").map(String.init)
    }
    var found: [[String: Any]] = []
    func add(_ row: OpaquePointer, _ snippet: String) {
        let title = text(row, 1)
        var entry: [String: Any] = [
            "id": Int(sqlite3_column_int64(row, 0)), "title": title,
            "feed": text(row, 2), "published": text(row, 3),
            "link": text(row, 4), "unread": sqlite3_column_int(row, 5) == 0,
            "snippet": snippet,
        ]
        if !terms.isEmpty {
            let normalized = normalizeForSearch(title)
            entry["in_title"] = terms.contains { normalized.contains($0) }
        }
        found.append(entry)
    }
    let titleFirst: (sql: String, args: [String]) =
        terms.isEmpty
        ? ("", [])
        : (
            "CASE WHEN " + terms.map { _ in "instr(lower(a.title), ?) > 0" }.joined(separator: " OR ")
                + " THEN 0 ELSE 1 END,",
            terms.map { $0.lowercased() }
        )
    let failure: String?
    if ranked, let match = parsed.match {
        failure = query(
            """
            SELECT a.id, a.title, f.title, a.pub_date, a.link, a.read,
                snippet(articles_fts, -1, '', '', '…', ?)
            FROM articles_fts
            JOIN articles a ON a.id = articles_fts.rowid
            JOIN feeds f ON f.id = a.feed_id
            WHERE articles_fts MATCH ?\(extra.sql)
            ORDER BY bm25(articles_fts, 10.0, 3.0, 1.0) LIMIT 500
            """, [length, match] + extra.args
        ) { add($0, plain(text($0, 6))) }
    } else {
        failure = query(
            """
            SELECT a.id, a.title, f.title, a.pub_date, a.link, a.read,
                CASE WHEN a.summary <> '' THEN a.summary ELSE a.content END
            FROM articles a JOIN feeds f ON f.id = a.feed_id
            WHERE 1 = 1\(extra.sql)\(clause.sql)
            ORDER BY \(titleFirst.sql) a.pub_date DESC LIMIT 500
            """, extra.args + clause.args + titleFirst.args
        ) { add($0, String(plain(text($0, 6)).prefix(length * 7))) }
    }
    if let failure { return ["error": failure] }
    var stories = Stories()
    var merged: [[String: Any]] = []
    var position: [Int: Int] = [:]
    for entry in found {
        let story = stories.id(
            link: entry["link"] as? String ?? "",
            title: entry["title"] as? String ?? "")
        guard let at = position[story] else {
            position[story] = merged.count
            merged.append(entry)
            continue
        }
        merged[at]["copies"] = (merged[at]["copies"] as? Int ?? 1) + 1
        var feeds = merged[at]["also_in"] as? [String] ?? []
        let feed = entry["feed"] as? String ?? ""
        if feed != merged[at]["feed"] as? String, !feeds.contains(feed) {
            feeds.append(feed)
        }
        if !feeds.isEmpty { merged[at]["also_in"] = feeds }
    }
    if !ranked, !terms.isEmpty {
        merged =
            merged.filter { $0["in_title"] as? Bool == true }
            + merged.filter { $0["in_title"] as? Bool != true }
    }
    let page = Array(merged.dropFirst(offset).prefix(limit))
    if page.isEmpty, offset == 0, args["corrected"] == nil,
        let fixed = corrected(original)
    {
        var retry = args
        retry["query"] = fixed
        retry["corrected"] = true
        if var result = search(retry) as? [String: Any],
            (result["articles"] as? [[String: Any]])?.isEmpty == false
        {
            result["corrected_to"] = fixed
            return result
        }
    }
    var result: [String: Any] = ["articles": page]
    if merged.count > offset + limit { result["next_offset"] = offset + limit }
    return result
}
