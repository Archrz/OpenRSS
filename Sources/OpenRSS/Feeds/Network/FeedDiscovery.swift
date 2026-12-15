import Foundation

extension FeedClient {
    private static let linkTag = try! Regex(#"<link\b[^>]*>"#).ignoresCase()
    private static let alternateRel = try! Regex(
        #"rel\s*=\s*["']alternate["']"#
    ).ignoresCase()
    private static let feedType = try! Regex(
        #"type\s*=\s*["'][^"']*(rss|atom|json)"#
    ).ignoresCase()
    private static let hrefValue = try! Regex(#"href\s*=\s*["']([^"']+)["']"#)
        .ignoresCase()

    static func discoverFeed(in data: Data, base: URL) -> URL? {
        let html = String(decoding: data, as: UTF8.self)
        return html.matches(of: linkTag).lazy
            .map { String(html[$0.range]) }
            .filter {
                $0.firstMatch(of: alternateRel) != nil
                    && $0.firstMatch(of: feedType) != nil
            }
            .compactMap { tag -> URL? in
                guard
                    let href = tag.firstMatch(of: hrefValue)?.output[1]
                        .substring
                else { return nil }
                return URL(string: String(href), relativeTo: base)?.absoluteURL
            }
            .first
    }
}
