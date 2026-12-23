import Foundation

extension Library {
    func addFeed(_ input: String) async -> String? {
        var url = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return nil }
        if !url.contains("://") { url = "https://" + url }
        guard FeedURL.isWeb(url) else {
            return FeedError.badURL.errorDescription
        }

        let key = FeedURL.key(url)
        if let existing = feeds.first(where: { FeedURL.key($0.url) == key }) {
            return "Already subscribed to \(existing.title)."
        }
        do {
            try db.run(
                "INSERT OR IGNORE INTO feeds(url, title) VALUES(?, ?)",
                [url, url])
        } catch {
            return "Couldn't save the subscription."
        }
        reload()
        guard let feed = feeds.first(where: { $0.url == url }) else {
            return nil
        }
        await refresh(feed)
        return failures[feed.id]
    }

    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let now = Date()
        let due = feeds.filter {
            FeedURL.isWeb($0.url) && (backoff[$0.id] ?? .distantPast) <= now
        }
        let fetch = fetcher
        await Library.slidingWindow(
            due, limit: maxConcurrentFetches,
            work: { feed -> (Feed, Result<FetchResult, Error>) in
                do { return (feed, .success(try await fetch(feed))) } catch {
                    return (feed, .failure(error))
                }
            },
            each: { apply($0.1, to: $0.0) })
        lastRefreshed = Date()
        reload()
    }

    @MainActor
    static func slidingWindow<Item: Sendable, Output: Sendable>(
        _ items: [Item], limit: Int,
        work: @escaping @Sendable (Item) async -> Output,
        each: (Output) -> Void
    ) async {
        await withTaskGroup(of: Output.self) { group in
            var next = items.makeIterator()
            var running = 0
            while running < max(limit, 1), let item = next.next() {
                group.addTask { await work(item) }
                running += 1
            }
            while let output = await group.next() {
                each(output)
                if let item = next.next() { group.addTask { await work(item) } }
            }
        }
    }

    func refresh(_ feed: Feed) async {
        do { apply(.success(try await fetcher(feed)), to: feed) } catch {
            apply(.failure(error), to: feed)
        }
        reload()
    }

    private func apply(_ result: Result<FetchResult, Error>, to feed: Feed) {
        guard feeds.contains(where: { $0.id == feed.id }) else { return }
        switch result {
        case .failure(let error):
            failures[feed.id] = FeedError.message(for: error)
            if case FeedError.rateLimited(let seconds) = error {
                backoff[feed.id] = Date().addingTimeInterval(
                    TimeInterval(seconds))
            }
        case .success(let fetched):
            failures[feed.id] = nil
            backoff[feed.id] = nil
            if !fetched.notModified, let added = try? store(fetched, in: feed) {
                switch added.alerts.first {
                case let hit?:
                    Notifier.post(
                        feed: "Matching articles", count: added.alerts.count,
                        firstTitle: hit)
                case nil where feed.notify && added.count > 0:
                    Notifier.post(
                        feed: feed.title, count: added.count,
                        firstTitle: added.firstTitle)
                default:
                    break
                }
            }
        }
    }

    @discardableResult
    private func store(_ fetched: FetchResult, in feed: Feed) throws -> (
        count: Int, firstTitle: String, alerts: [String]
    ) {
        let alertWords = Prefs.alertWords
        let mutedWords = Prefs.mutedWords
        let now = Date().sqlText
        let known = try db.query(
            "SELECT count(*) FROM articles WHERE feed_id = ?", [feed.id]
        ) { $0.int(0) }[0]
        var added: (count: Int, firstTitle: String, alerts: [String]) = (0, "", [])
        try db.inTransaction {
            if let resolved = fetched.resolvedURL {
                try db.run(
                    "UPDATE OR IGNORE feeds SET url = ? WHERE id = ?",
                    [resolved, feed.id])
            }
            if !fetched.title.isEmpty, feed.title == feed.url {
                try db.run(
                    "UPDATE feeds SET title = ? WHERE id = ?",
                    [fetched.title, feed.id])
            }
            let articles =
                articleCap > 0
                ? fetched.articles.sorted {
                    ($0.pubDate ?? .distantPast) > ($1.pubDate ?? .distantPast)
                }.prefix(articleCap) : fetched.articles[...]
            for article in articles where FeedURL.isWeb(article.link) {
                let summary = summarize(article.content)
                let text = "\(article.title) \(summary)".lowercased()
                let muted = Prefs.matches(mutedWords, in: text)
                let alert =
                    known > 0 && !muted && Prefs.matches(alertWords, in: text)
                try db.run(
                    """
                    INSERT OR IGNORE INTO articles(feed_id, link, title, author, author_email, pub_date, summary, content, fetched_at, alert)
                    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    [
                        feed.id, article.link, article.title, article.author,
                        article.authorEmail,
                        article.pubDate?.sqlText ?? "",
                        summary, article.content, now, alert ? 1 : 0,
                    ]
                )
                if db.changes > 0, known > 0, !muted {
                    added.count += 1
                    if added.firstTitle.isEmpty {
                        added.firstTitle = article.title
                    }
                    if alert { added.alerts.append(article.title) }
                }
            }
            try db.run(
                "UPDATE feeds SET etag = ?, last_modified = ? WHERE id = ?",
                [fetched.etag, fetched.lastModified, feed.id])
            if articleCap > 0 {
                try db.run(
                    """
                    DELETE FROM articles WHERE feed_id = ? AND starred = 0 AND id NOT IN (
                        SELECT id FROM articles WHERE feed_id = ? ORDER BY pub_date DESC, fetched_at DESC LIMIT ?
                    )
                    """,
                    [feed.id, feed.id, articleCap]
                )
            }
        }
        return added
    }
}
