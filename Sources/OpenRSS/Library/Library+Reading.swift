import AppKit
import Foundation

extension Library {
    func fullArticle(_ id: Int64) -> (article: Article, content: String)? {
        try? db.query(
            "SELECT \(Article.columns), a.content FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?",
            [id]
        ) { (Article(row: $0), $0.text(9)) }.first
    }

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
    func setStarred(_ id: Int64, _ starred: Bool) {
        try? db.run(
            "UPDATE articles SET starred = ? WHERE id = ?",
            [starred ? 1 : 0, id])
        update(id) { $0.starred = starred }
        if selectedFeed == Library.starredID { loadArticles() }
    }

    func markFeedRead(_ id: Int64) {
        let filter = scope(for: id)
        try? db.run(
            "UPDATE articles AS a SET read = 1 WHERE \(filter.sql)", filter.args
        )
        loadArticles()
    }

    func markFeedRead(_ id: Int64) {
        try? db.run("UPDATE articles SET read = 1 WHERE feed_id = ?", [id])
        loadArticles()
    func setFolder(_ folder: String, for feed: Feed) {
        try? db.run(
            "UPDATE feeds SET folder = ? WHERE id = ?",
            [folder.trimmingCharacters(in: .whitespaces), feed.id])
        reload()
    }

    func clearArticles() {
        selectedArticle = nil
        try? db.run("DELETE FROM articles WHERE starred = 0")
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
        let current = ArticleExtractor.version
        let (fullPage, version) =
            (try? db.query(
                "SELECT f.full_page, a.full FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?",
                [article.id]
            ) { ($0.int(0) == 1, Int($0.int(1))) }.first) ?? (false, 0)
        let refresh = version < current && (fullPage || version > 0)
        let textLength = stored.replacingOccurrences(
            of: "<[^>]*>", with: "", options: .regularExpression
        ).count
        if textLength >= 1000 && !refresh { return stored }
        if let extracted = await ArticleExtractor.fetch(
            article.link, title: article.title),
            refresh || extracted.count > stored.count
                || (extracted.contains("<audio") && !stored.contains("<audio"))
        {
            try? db.run(
                "UPDATE articles SET content = ?, full = ? WHERE id = ?",
                [extracted, current, article.id])
            return extracted
        }
        if version > 0 || textLength >= 400 { return stored }
        return stored
            + "<p class=\"meta\">The full article couldn’t be loaded here. Use Open in Browser to read the rest.</p>"
    }
}
