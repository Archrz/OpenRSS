import Foundation

extension FeedClient {
    static func discoverFeed(in data: Data, base: URL) -> URL? {
        let html = String(decoding: data, as: UTF8.self)
        let linkTag = try! Regex(#"<link\b[^>]*>"#).ignoresCase()
        let tags = html.matches(of: linkTag).map { String(html[$0.range]) }
        for tag in tags {
            let isFeedLink = tag.range(of: #"rel\s*=\s*["']alternate["']"#, options: [.regularExpression, .caseInsensitive]) != nil
                && tag.range(of: #"type\s*=\s*["'][^"']*(rss|atom|json)"#, options: [.regularExpression, .caseInsensitive]) != nil
            guard isFeedLink,
                  let hrefRange = tag.range(of: #"href\s*=\s*["']([^"']+)["']"#, options: [.regularExpression, .caseInsensitive]) else { continue }
            let href = tag[hrefRange].replacingOccurrences(of: #"href\s*=\s*["']|["']$"#, with: "", options: [.regularExpression, .caseInsensitive])
            if let url = URL(string: href, relativeTo: base)?.absoluteURL { return url }
        }
        return nil
    }
}
