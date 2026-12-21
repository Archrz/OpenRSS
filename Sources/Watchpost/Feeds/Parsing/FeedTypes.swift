import Foundation

struct ParsedArticle {
    var link: String
    var title: String
    var author: String
    var authorEmail: String
    var pubDate: Date?
    var content: String
    var guid: String = ""
}

struct FetchResult {
    var title: String
    var articles: [ParsedArticle]
    var etag = ""
    var lastModified = ""
    var notModified = false
    var resolvedURL: String?
}

enum FeedError: LocalizedError, Equatable {
    case badURL
    case status(Int)
    case unrecognized
    case tooLarge
    case rateLimited(retryAfter: Int)

    var errorDescription: String? {
        switch self {
        case .badURL: "That isn't a valid URL."
        case .status(let code): "The server answered with HTTP \(code)."
        case .unrecognized:
            "Not a feed: no RSS, Atom or JSON feed found at that address."
        case .tooLarge: "The response is larger than 10 MB, so it was skipped."
        case .rateLimited(let seconds):
            "The server asked us to wait \(Self.wait(seconds)) before retrying."
        }
    }

    private static func wait(_ seconds: Int) -> String {
        seconds >= 120 ? "\(seconds / 60) minutes" : "\(seconds) seconds"
    }

    static func message(for error: Error) -> String {
        if let feed = error as? FeedError {
            return feed.errorDescription ?? "Couldn't refresh this feed."
        }
        if let url = error as? URLError {
            switch url.code {
            case .timedOut:
                return "The server took too long to respond (timed out)."
            case .notConnectedToInternet, .networkConnectionLost,
                .dataNotAllowed, .internationalRoamingOff:
                return "You appear to be offline."
            case .cannotFindHost, .dnsLookupFailed:
                return "The server couldn't be found."
            case .cannotConnectToHost:
                return "The server refused the connection."
            case .secureConnectionFailed, .serverCertificateUntrusted,
                .serverCertificateHasBadDate,
                .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
                .clientCertificateRejected:
                return "A secure connection couldn't be made."
            case .badURL, .unsupportedURL: return "That isn't a valid URL."
            case .cancelled: return "The refresh was cancelled."
            default: return "A network error stopped the refresh."
            }
        }
        return "Couldn't refresh this feed."
    }
}

enum FeedURL {
    static func key(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = text.firstIndex(of: "#") { text = String(text[..<hash]) }
        if let scheme = text.range(of: "://") {
            text = String(text[scheme.upperBound...])
        }
        let slash = text.firstIndex(of: "/") ?? text.endIndex
        var host = text[..<slash].lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var rest = String(text[slash...])
        while rest.hasSuffix("/") { rest.removeLast() }
        return host + rest
    }

    static func isWeb(_ raw: String) -> Bool {
        guard
            let url = URL(
                string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
            let scheme = url.scheme?.lowercased(), url.host?.isEmpty == false
        else { return false }
        return scheme == "http" || scheme == "https"
    }
}
