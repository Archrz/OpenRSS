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
            "Watchpost/1.0 (RSS reader)", forHTTPHeaderField: "User-Agent")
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
        let start = data.firstIndex { !" \n\r\t".utf8.contains($0) }
        let data = start.map { data[$0...] } ?? data
        if data.first == UInt8(ascii: "{") {
            return try JSONFeedParser.parse(data)
        }
        if let result = parseXML(data), !result.articles.isEmpty {
            return result
        }
        let repaired = repairXML(data).flatMap(parseXML)
        guard let result = repaired ?? parseXML(data) else {
            throw FeedError.unrecognized
        }
        return result
    }

    private static func parseXML(_ data: Data) -> FetchResult? {
        let delegate = XMLFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        let complete = parser.parse()
        guard !delegate.title.isEmpty || !delegate.articles.isEmpty,
            complete || !delegate.articles.isEmpty
        else { return nil }
        return FetchResult(title: delegate.title, articles: delegate.articles)
    }

    private static let strayAmpersand =
        #/<!\[CDATA\[[\s\S]*?\]\]>|&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#[xX][0-9a-fA-F]+);)/#

    private static func repairXML(_ data: Data) -> Data? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let fixed = text.replacing(strayAmpersand) { match in
            match.output.hasPrefix("&") ? "&amp;" : String(match.output)
        }
        return Data(fixed.utf8)
    }
}
