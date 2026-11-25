import Foundation

struct ParsedArticle {
    var link: String
    var title: String
    var author: String
    var authorEmail: String
    var pubDate: Date?
    var content: String
}

struct FetchResult {
    var title: String
    var articles: [ParsedArticle]
    var etag = ""
    var lastModified = ""
    var notModified = false
    var resolvedURL: String?
}

enum FeedError: LocalizedError {
    case badURL
    case status(Int)
    case unrecognized

    var errorDescription: String? {
        switch self {
        case .badURL: "That isn't a valid URL."
        case .status(let code): "The server answered with HTTP \(code)."
        case .unrecognized: "No feed found at that address."
        }
    }
}
