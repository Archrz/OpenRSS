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
        func find(_ patterns: String...) -> String {
            for pattern in patterns {
                if let match = try? Regex(pattern).ignoresCase().firstMatch(
                    in: text),
                    let found = match.output[1].substring
                {
                    let clean = String(found).plainText
                    if !clean.isEmpty { return clean }
                }
            }
            return ""
        }
        let heading = find(#"<h1\b[^>]*>([\s\S]*?)</h1>"#)
        let og = find(
            #"<meta\b[^>]*property=["']og:title["'][^>]*content=["']([^"']*)"#,
            #"<meta\b[^>]*content=["']([^"']*)["'][^>]*property=["']og:title["']"#
        )
        let page = find(#"<title\b[^>]*>([\s\S]*?)</title>"#)
        let matching = og.isEmpty ? heading : og
        return (
            [og, heading, page].first { !$0.isEmpty } ?? "",
            matching.isEmpty ? nil : matching
        )
    }

    private static func mentionsTitle(_ html: String, title: String?) -> Bool {
        guard let title else { return true }
        let text = html.plainText.lowercased()
        let words = title.lowercased().split { !$0.isLetter && !$0.isNumber }
            .map(String.init).filter { $0.count > 3 }
        return words.isEmpty
            || Double(words.filter(text.contains).count) / Double(words.count)
                >= 0.4
    }
}
