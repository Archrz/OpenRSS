import Foundation

enum FeedClient {
    static func fetch(_ feed: Feed, discovering: Bool = true) async throws
        -> FetchResult
    {
        guard FeedURL.isWeb(feed.url), let url = URL(string: feed.url) else {
            throw FeedError.badURL
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(
            "OpenRSS/1.0 (RSS reader)", forHTTPHeaderField: "User-Agent")
        if !feed.etag.isEmpty {
            request.setValue(feed.etag, forHTTPHeaderField: "If-None-Match")
        }
        if !feed.lastModified.isEmpty {
            request.setValue(
                feed.lastModified, forHTTPHeaderField: "If-Modified-Since")
        }

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let http = response as? HTTPURLResponse
        if http?.statusCode == 304 {
            return FetchResult(title: "", articles: [], notModified: true)
        }
        try check(
            status: http?.statusCode ?? 0,
            retryAfter: http?.value(forHTTPHeaderField: "Retry-After"),
            length: response.expectedContentLength)
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > maxBytes { throw FeedError.tooLarge }
        }

        var result: FetchResult
        do {
            result = try parse(data)
        } catch FeedError.unrecognized {
            guard discovering, let alternate = discoverFeed(in: data, base: url)
            else {
                throw FeedError.unrecognized
            }
            var other = feed
            other.url = alternate.absoluteString
            other.etag = ""
            other.lastModified = ""
            var found = try await fetch(other, discovering: false)
            found.resolvedURL = other.url
            return found
        }
        result.etag = http?.value(forHTTPHeaderField: "ETag") ?? ""
        result.lastModified =
            http?.value(forHTTPHeaderField: "Last-Modified") ?? ""
        return result
    }

    static let maxBytes = 10 * 1024 * 1024

    static func check(status: Int, retryAfter: String?, length: Int64) throws {
        if status == 429 || status == 503 {
            let seconds =
                Int(retryAfter?.trimmingCharacters(in: .whitespaces) ?? "")
                ?? 300
            throw FeedError.rateLimited(retryAfter: min(max(seconds, 30), 3600))
        }
        guard status == 200 else { throw FeedError.status(status) }
        if length > Int64(maxBytes) { throw FeedError.tooLarge }
    }

    static func parse(_ data: Data) throws -> FetchResult {
        let firstByte = data.first { !" \n\r\t".utf8.contains($0) }
        if firstByte == UInt8(ascii: "{") {
            return try JSONFeedParser.parse(data)
        }

        let delegate = XMLFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(),
            !delegate.title.isEmpty || !delegate.articles.isEmpty
        else {
            throw FeedError.unrecognized
        }
        return FetchResult(title: delegate.title, articles: delegate.articles)
    }
}
