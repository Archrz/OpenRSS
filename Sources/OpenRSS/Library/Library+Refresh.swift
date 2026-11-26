import Foundation

extension Library {
    func addFeed(_ input: String) async -> String? {
        var url = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return nil }
        if !url.contains("://") { url = "https://" + url }

        do {
            let existing = try db.query("SELECT id FROM feeds WHERE url = ?", [url]) { $0.int(0) }
            if existing.isEmpty {
                try db.run("INSERT INTO feeds(url, title) VALUES(?, ?)", [url, url])
            }
        } catch {
            return error.localizedDescription
        }
        reload()
        guard let feed = feeds.first(where: { $0.url == url }) else { return nil }
        await refresh(feed)
        return failures[feed.id]
    }

    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        await withTaskGroup(of: (Feed, Result<FetchResult, Error>).self) { group in
            for feed in feeds {
                group.addTask {
                    do { return (feed, .success(try await FeedClient.fetch(feed))) } catch { return (feed, .failure(error)) }
                }
            }
            for await (feed, result) in group {
                apply(result, to: feed)
            }
        }
        lastRefreshed = Date()
        reload()
    }

    func refresh(_ feed: Feed) async {
        let result: Result<FetchResult, Error>
        do { result = .success(try await FeedClient.fetch(feed)) } catch { result = .failure(error) }
        apply(result, to: feed)
        reload()
    }

    private func apply(_ result: Result<FetchResult, Error>, to feed: Feed) {
        switch result {
        case .failure(let error):
            failures[feed.id] = error.localizedDescription
        case .success(let fetched):
            failures[feed.id] = nil
            if !fetched.notModified {
                try? store(fetched, in: feed)
            }
        }
    }

    private func store(_ fetched: FetchResult, in feed: Feed) throws {
        let now = Date().sqlText
        try db.inTransaction {
            if let resolved = fetched.resolvedURL {
                try db.run("UPDATE OR IGNORE feeds SET url = ? WHERE id = ?", [resolved, feed.id])
            }
            if !fetched.title.isEmpty, feed.title == feed.url {
                try db.run("UPDATE feeds SET title = ? WHERE id = ?", [fetched.title, feed.id])
            }
            for article in fetched.articles where !article.link.isEmpty {
                try db.run(
                    """
                    INSERT OR IGNORE INTO articles(feed_id, link, title, author, author_email, pub_date, summary, content, fetched_at)
                    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    [feed.id, article.link, article.title, article.author, article.authorEmail,
                     article.pubDate?.sqlText ?? "", summarize(article.content), article.content, now]
                )
            }
            try db.run("UPDATE feeds SET etag = ?, last_modified = ? WHERE id = ?", [fetched.etag, fetched.lastModified, feed.id])
            if articleCap > 0 {
                try db.run(
                    """
                    DELETE FROM articles WHERE feed_id = ? AND id NOT IN (
                        SELECT id FROM articles WHERE feed_id = ? ORDER BY pub_date DESC, fetched_at DESC LIMIT ?
                    )
                    """,
                    [feed.id, feed.id, articleCap]
                )
            }
        }
    }
}
