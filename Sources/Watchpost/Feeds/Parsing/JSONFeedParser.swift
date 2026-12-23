import Foundation

enum JSONFeedParser {
    static func parse(_ data: Data) throws -> FetchResult {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let feed = try? decoder.decode(JSONFeed.self, from: data) else {
            throw FeedError.unrecognized
        }

        let articles = feed.items.map { item in
            ParsedArticle(
                link: item.url ?? item.externalUrl ?? item.id ?? "",
                title: item.title ?? "",
                author: item.authors?.first?.name ?? item.author?.name ?? "",
                authorEmail: "",
                pubDate: (item.datePublished ?? item.dateModified).flatMap(
                    parseDate),
                content: item.contentHtml ?? item.contentText ?? item.summary
                    ?? ""
            )
        }
        return FetchResult(title: feed.title ?? "", articles: articles)
    }
}

private struct JSONFeed: Decodable {
    struct Author: Decodable {
        var name: String?
    }

    struct Item: Decodable {
        var id: String?
        var url: String?
        var externalUrl: String?
        var title: String?
        var contentHtml: String?
        var contentText: String?
        var summary: String?
        var datePublished: String?
        var dateModified: String?
        var authors: [Author]?
        var author: Author?
    }

    var title: String?
    var items: [Item]
}
