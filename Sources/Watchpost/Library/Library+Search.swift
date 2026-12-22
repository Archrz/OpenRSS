import Foundation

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
        guard !keywords(in: text).isEmpty else {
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
        let words = keywords(in: text)
        func quoted(_ word: String) -> String {
            "\"" + word.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let excluded = exclusions(in: text)
        let scope = scope(for: selectedFeed)
        let latin = words.filter { !$0.contains(where: \.isCJK) }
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

        if !latin.isEmpty {
            let match =
                "("
                + latin.map {
                    "("
                        + $0.split(separator: "+").map { quoted(String($0)) + "*" }
                        .joined(separator: " AND ") + ")"
                }.joined(separator: " OR ") + ")"
                + excluded.map { " NOT " + quoted($0) }.joined()
            let rows =
                (try? db.query(
                    """
                    SELECT \(Article.columns), substr(a.content, 1, 40000), bm25(articles_fts, 10.0, 3.0, 1.0) FROM articles_fts
                    JOIN articles a ON a.id = articles_fts.rowid
                    JOIN feeds f ON f.id = a.feed_id
                    WHERE articles_fts MATCH ? AND \(scope.sql)
                    ORDER BY bm25(articles_fts, 10.0, 3.0, 1.0) LIMIT 250
                    """,
                    [match] + scope.args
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
                    WHERE \(scope.sql) AND (a.title LIKE ? OR a.summary LIKE ? OR a.content LIKE ?)
                    ORDER BY a.pub_date DESC LIMIT 200
                    """,
                    scope.args + [like, like, like]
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
        var changed = false
        let fixed = tokens(in: text).map { token -> String in
            guard !token.quoted, !token.text.hasPrefix("-") else {
                return token.quoted ? "\"\(token.text)\"" : token.text
            }
            let parts = token.text.split(separator: "+", omittingEmptySubsequences: false).map {
                part -> String in
                let word = normalizeForSearch(String(part))
                guard word.count >= 4, !word.contains(where: \.isCJK),
                    let best = closestTerm(to: word)
                else { return String(part) }
                changed = true
                return best
            }
            return parts.joined(separator: "+")
        }
        return changed ? fixed.joined(separator: " ") : nil
    }

    private func closestTerm(to word: String) -> String? {
        let exists =
            (try? db.query(
                "SELECT 1 FROM articles_vocab WHERE term >= ? AND term < ? LIMIT 1",
                [word, word + "\u{10FFFF}"]
            ) { $0.int(0) }) ?? []
        guard exists.isEmpty else { return nil }
        let limit = word.count >= 7 ? 2 : 1
        let rows =
            (try? db.query(
                "SELECT term, doc FROM articles_vocab WHERE substr(term, 1, 1) = ? AND length(term) BETWEEN ? AND ?",
                [String(word.prefix(1)), word.count - limit, word.count + limit]
            ) { ($0.text(0), $0.int(1)) }) ?? []
        return rows.compactMap { term, docs -> (String, Int, Int64)? in
            editDistance(word, term, limit: limit).map { (term, $0, docs) }
        }
        .min { ($0.1, -$0.2) < ($1.1, -$1.2) }?.0
    }
}
