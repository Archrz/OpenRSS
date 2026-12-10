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

    func search() {
        let words = keywords(in: query)
        guard !words.isEmpty else {
            results = []
            return
        }
        let match = words.map {
            "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        .joined(separator: " OR ")
        let candidates =
            (try? db.query(
                """
                SELECT \(Article.columns), a.content FROM articles_fts
                JOIN articles a ON a.id = articles_fts.rowid
                JOIN feeds f ON f.id = a.feed_id
                WHERE articles_fts MATCH ? ORDER BY bm25(articles_fts)
                """,
                [match]
            ) { (row) -> (article: Article, text: String) in
                let article = Article(row: row)
                return (
                    article: article,
                    text: "\(article.title) \(article.summary) \(row.text(9))"
                )
            }) ?? []
        results = rank(candidates, keywords: words)
    }
}
