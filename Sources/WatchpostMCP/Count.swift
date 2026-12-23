import Foundation
import SQLite3
import SearchSyntax

func count(_ args: [String: Any]) -> Any {
    guard let pattern = args["pattern"] as? String,
        let regex = try? NSRegularExpression(
            pattern: pattern, options: [.caseInsensitive])
    else { return ["error": "pattern must be a valid regular expression"] }
    let parsed = SearchQuery(args["query"] as? String ?? "")
    let extra = parsed.conditions
    let clause = keywordClause(parsed)
    struct Hit {
        var shown: String
        var context: String
        var stories = Set<Int>()
        var examples: [Int] = []
    }
    let limit = min(max(args["limit"] as? Int ?? 10, 1), 50)
    var scanned = 0
    var stories = Stories()
    var allStories = Set<Int>()
    var withMatches = Set<Int>()
    var seen: [String: Hit] = [:]
    let failure = query(
        "SELECT a.id, a.title, a.summary, a.content, a.link FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE 1 = 1"
            + extra.sql + clause.sql, extra.args + clause.args
    ) {
        scanned += 1
        let id = Int(sqlite3_column_int64($0, 0))
        let story = stories.id(link: text($0, 4), title: text($0, 1))
        allStories.insert(story)
        let body = plain("\(text($0, 1)) \(text($0, 2)) \(text($0, 3))")
        for match in regex.matches(
            in: body, range: NSRange(body.startIndex..., in: body))
        {
            guard let span = Range(match.range, in: body) else { continue }
            let shown = String(body[span])
            var hit =
                seen[shown.lowercased()]
                ?? Hit(shown: shown, context: context(body, span, 100))
            if hit.stories.insert(story).inserted && hit.examples.count < 3 {
                hit.examples.append(id)
            }
            seen[shown.lowercased()] = hit
            withMatches.insert(story)
        }
    }
    if let failure { return ["error": failure] }
    let ranked = seen.values.sorted { $0.stories.count > $1.stories.count }
    return [
        "articles_scanned": scanned, "stories_scanned": allStories.count,
        "stories_with_matches": withMatches.count,
        "unique_matches": ranked.count,
        "top": ranked.prefix(limit).map {
            [
                "match": $0.shown, "stories": $0.stories.count,
                "example_ids": $0.examples, "context": $0.context,
            ]
        },
    ]
}
