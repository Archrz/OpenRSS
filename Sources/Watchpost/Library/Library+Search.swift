import Foundation
import SearchSyntax

extension Library {
    func saveCurrentSearch() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !savedSearches.contains(text) else { return }
        savedSearches.append(text)
    }

    func removeSavedSearch(_ text: String) {
        savedSearches.removeAll { $0 == text }
    }

    func search() async {
        let text = query
        guard !SearchQuery(text).isEmpty else {
            results = []
            correction = nil
            return
        }
        let found = await runSearch(text)
        guard !Task.isCancelled, text == query else { return }
        if found.isEmpty, let fixed = corrected(text) {
            let retry = await runSearch(fixed)
            guard !Task.isCancelled, text == query else { return }
            results = retry
            correction = retry.isEmpty ? nil : fixed
        } else {
            results = found
            correction = nil
        }
    }

    private func runSearch(_ text: String) async -> [SearchResult] {
        let parsed = SearchQuery(text)
        let words = parsed.keywords
        let excluded = parsed.exclusions
        let scope = scope(for: selectedFeed)
        let extra = parsed.conditions
        let cjk = words.filter { $0.contains(where: \.isCJK) }
        var candidates: [(article: Article, text: String)] = []
        var scores: [Int64: Double] = [:]
        var seen = Set<Int64>()

        func add(_ row: Row) -> (article: Article, text: String) {
            let article = Article(row: row)
            return (
                article: article,
                text: "\(article.title) \(article.summary) \(row.text(9))"
            )
        }

        if words.isEmpty {
            let rows =
                (try? db.query(
                    """
                    SELECT \(Article.columns) FROM articles a JOIN feeds f ON f.id = a.feed_id
                    WHERE \(scope.sql)\(extra.sql) ORDER BY a.pub_date DESC LIMIT 250
                    """,
                    scope.args + extra.args) { Article(row: $0) }) ?? []
            return rows.map { SearchResult(article: $0, matched: 1, total: 1) }
        }
        if let match = parsed.match {
            let rows =
                (try? db.query(
                    """
                    SELECT \(Article.columns), substr(a.content, 1, 40000), bm25(articles_fts, 10.0, 3.0, 1.0) FROM articles_fts
                    JOIN articles a ON a.id = articles_fts.rowid
                    JOIN feeds f ON f.id = a.feed_id
                    WHERE articles_fts MATCH ? AND \(scope.sql)\(extra.sql)
                    ORDER BY bm25(articles_fts, 10.0, 3.0, 1.0) LIMIT 250
                    """,
                    [match] + scope.args + extra.args
                ) { row in (add(row), row.double(10)) }) ?? []
            for (candidate, score) in rows where seen.insert(candidate.article.id).inserted {
                candidates.append(candidate)
                scores[candidate.article.id] = score
            }
        }
        for word in cjk {
            let part = word.split(separator: "+").first { $0.contains(where: \.isCJK) }
            let like = "%\(part ?? "")%"
            let rows =
                (try? db.query(
                    """
                    SELECT \(Article.columns), a.content FROM articles a
                    JOIN feeds f ON f.id = a.feed_id
                    WHERE \(scope.sql)\(extra.sql) AND (a.title LIKE ? OR a.summary LIKE ? OR a.content LIKE ?)
                    ORDER BY a.pub_date DESC LIMIT 200
                    """,
                    scope.args + extra.args + [like, like, like]
                ) { add($0) }) ?? []
            for candidate in rows where seen.insert(candidate.article.id).inserted {
                candidates.append(candidate)
            }
        }
        let pending = candidates
        let weights = scores
        return await Task.detached(priority: .userInitiated) {
            rank(pending, keywords: words, excluding: excluded, scores: weights)
        }.value
    }

    private func corrected(_ text: String) -> String? {
        _ = try? db.run(
            "CREATE VIRTUAL TABLE IF NOT EXISTS articles_vocab USING fts5vocab('articles_fts', 'row')")
        return SearchQuery(text).corrected { word in
            closestTerm(
                to: word,
                exists: { word in
                    !((try? db.query(
                        "SELECT 1 FROM articles_vocab WHERE term >= ? AND term < ? LIMIT 1",
                        [word, word + "\u{10FFFF}"]
                    ) { $0.int(0) }) ?? []).isEmpty
                },
                candidates: { first, lengths in
                    (try? db.query(
                        "SELECT term, doc FROM articles_vocab WHERE substr(term, 1, 1) = ? AND length(term) BETWEEN ? AND ?",
                        [first, lengths.lowerBound, lengths.upperBound]
                    ) { (term: $0.text(0), docs: Int($0.int(1))) }) ?? []
                })
        }
    }
}
