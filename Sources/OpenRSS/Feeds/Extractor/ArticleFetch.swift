import Foundation
import os

extension ArticleExtractor {
    private static let blockedLinks = OSAllocatedUnfairLock(
        initialState: Set<String>())

    static func fetch(_ link: String, title: String? = nil) async -> String? {
        await fetchPage(link, title: title)?.html
    }

    static func fetchPage(_ link: String, title: String? = nil) async -> (
        html: String, pageTitle: String
    )? {
        guard let url = URL(string: link),
            ["http", "https"].contains(url.scheme)
        else {
            return nil
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(browserAgent, forHTTPHeaderField: "User-Agent")
        var status = 0
        if let (data, response) = try? await URLSession.shared.data(
            for: request)
        {
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200, let page = read(data, title: title) {
                return page
            }
        }
        guard Prefs.browserFallback, [401, 403, 429, 503].contains(status),
            !blockedLinks.withLock({ $0.contains(link) })
        else { return nil }
        guard let data = await BrowserFetcher.fetch(url),
            let page = read(data, title: title),
            mentionsTitle(page.html, title: title)
        else {
            if !Task.isCancelled {
                blockedLinks.withLock { _ = $0.insert(link) }
            }
            return nil
        }
        return page
    }

    private static func read(_ data: Data, title: String?) -> (
        html: String, pageTitle: String
    )? {
        let titles = pageTitles(in: data)
        guard let html = extract(from: data, title: title ?? titles.heading)
        else { return nil }
        return (html, titles.display)
    }

    static func pageTitles(in data: Data) -> (display: String, heading: String?)
    {
        let text =
            String(data: data, encoding: .utf8) ?? String(
                data: data, encoding: .isoLatin1) ?? ""
        func first(_ pattern: String) -> String? {
            guard
                let range = text.range(
                    of: pattern, options: [.regularExpression, .caseInsensitive]),
                let inner = String(text[range]).range(
                    of: #">[\s\S]*<|content\s*=\s*"[^"]*"|content\s*=\s*'[^']*'"#,
                    options: .regularExpression)
            else { return nil }
            return String(String(text[range])[inner])
        }
        func clean(_ raw: String?) -> String {
            (raw ?? "")
                .replacingOccurrences(
                    of: #"^>|<$|^content\s*=\s*["']|["']$"#, with: "",
                    options: .regularExpression
                )
                .replacingOccurrences(
                    of: "<[^>]*>", with: " ", options: .regularExpression
                ).entitiesDecoded
                .replacingOccurrences(
                    of: #"\s+"#, with: " ", options: .regularExpression
                ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let heading = clean(first(#"<h1\b[^>]*>[\s\S]*?</h1>"#))
        let og = clean(
            first(#"<meta\b[^>]*property\s*=\s*["']og:title["'][^>]*>"#))
        let page = clean(first(#"<title\b[^>]*>[\s\S]*?</title>"#))
        let display = [og, heading, page].first { !$0.isEmpty } ?? ""
        let matching = og.isEmpty ? heading : og
        return (display, matching.isEmpty ? nil : matching)
    }

    private static func mentionsTitle(_ html: String, title: String?) -> Bool {
        guard let title else { return true }
        let text = html.replacingOccurrences(
            of: "<[^>]*>", with: " ", options: .regularExpression
        ).lowercased()
        let words = title.lowercased().split { !$0.isLetter && !$0.isNumber }
            .map(String.init).filter { $0.count > 3 }
        return words.isEmpty
            || Double(words.filter(text.contains).count) / Double(words.count)
                >= 0.4
    }
}
