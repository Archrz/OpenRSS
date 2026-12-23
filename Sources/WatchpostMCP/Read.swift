import Foundation

func article(_ args: [String: Any]) -> Any {
    let ids = (args["ids"] as? [Int]) ?? (args["id"] as? Int).map { [$0] } ?? []
    guard !ids.isEmpty else { return ["error": "ids is required"] }
    let cap = min(max(args["max_chars"] as? Int ?? 6000, 200), 20000)
    let find = (args["find"] as? String).flatMap {
        try? NSRegularExpression(pattern: $0, options: [.caseInsensitive])
    }
    var found: [[String: Any]] = []
    for id in ids.prefix(10) {
        var entry: [String: Any] = [
            "id": id, "error": "no article with that id",
        ]
        _ = query(
            """
            SELECT a.title, f.title, a.pub_date, a.link, a.summary, a.content
            FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?
            """, [id]
        ) {
            let body = plain(text($0, 5).isEmpty ? text($0, 4) : text($0, 5))
            entry = [
                "id": id, "title": text($0, 0), "feed": text($0, 1),
                "published": text($0, 2), "link": text($0, 3),
                "text": String(body.prefix(cap)), "total_chars": body.count,
                "truncated": body.count > cap,
            ]
            if let find {
                entry["excerpts"] = find.matches(
                    in: body, range: NSRange(body.startIndex..., in: body)
                )
                .prefix(5).compactMap { Range($0.range, in: body) }
                .map { context(body, $0, 150) }
            }
        }
        found.append(entry)
    }
    return ["articles": found]
}
