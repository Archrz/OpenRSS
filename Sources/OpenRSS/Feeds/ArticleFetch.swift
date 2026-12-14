import Foundation
import os

extension ArticleExtractor {
    private static let blockedLinks = OSAllocatedUnfairLock(
        initialState: Set<String>())

    static func fetch(_ link: String, title: String? = nil) async -> String? {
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
            if status == 200, let html = extract(from: data, title: title) {
                return html
            }
        }
        guard Prefs.browserFallback, [401, 403, 429, 503].contains(status),
            !blockedLinks.withLock({ $0.contains(link) })
        else { return nil }
        guard let data = await BrowserFetcher.fetch(url),
            let html = extract(from: data, title: title),
            mentionsTitle(html, title: title)
        else {
            if !Task.isCancelled {
                blockedLinks.withLock { _ = $0.insert(link) }
            }
            return nil
        }
        return html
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
