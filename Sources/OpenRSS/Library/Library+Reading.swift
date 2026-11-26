import Foundation

extension Library {
    func fullArticle(_ id: Int64) -> (article: Article, content: String, authorLine: String)? {
        try? db.query(
            "SELECT \(Article.columns), a.content FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?",
            [id]
        ) { (row) -> (article: Article, content: String, authorLine: String) in
            let article = Article(row: row)
            return (article, row.text(9), article.author)
        }.first
    }

    func setRead(_ id: Int64, _ read: Bool) {
        try? db.run("UPDATE articles SET read = ? WHERE id = ?", [read ? 1 : 0, id])
        if let index = articles.firstIndex(where: { $0.id == id }) { articles[index].read = read }
        if let index = results.firstIndex(where: { $0.article.id == id }) { results[index].article.read = read }
        loadCounts()
    }

    func markAllRead() {
        if selectedFeed > 0 {
            try? db.run("UPDATE articles SET read = 1 WHERE feed_id = ?", [selectedFeed])
        } else {
            try? db.run("UPDATE articles SET read = 1")
        }
        loadArticles()
    }

    func markFeedRead(_ id: Int64) {
        try? db.run("UPDATE articles SET read = 1 WHERE feed_id = ?", [id])
        loadArticles()
    }

    func clearArticles() {
        selectedArticle = nil
        try? db.run("DELETE FROM articles")
        results = []
        loadArticles()
    }

    func removeFeed(_ id: Int64) {
        try? db.run("DELETE FROM feeds WHERE id = ?", [id])
        failures[id] = nil
        if selectedFeed == id { selectedFeed = 0 }
        reload()
    }

    func readableContent(for article: Article, stored: String) async -> String {
        if stored.count >= 1500 { return stored }
        if let extracted = await ArticleExtractor.fetch(article.link, title: article.title), extracted.count > stored.count {
            try? db.run("UPDATE articles SET content = ?, full = 1 WHERE id = ?", [extracted, article.id])
            return extracted
        }
        return stored + "<p class=\"meta\">The full article couldn’t be loaded here. Use Open in Browser to read the rest.</p>"
    }
}
