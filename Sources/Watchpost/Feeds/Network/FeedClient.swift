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
        var chunk = [UInt8]()
        for try await byte in bytes {
            chunk.append(byte)
            if chunk.count >= 65536 {
                data.append(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
                if data.count > maxBytes { throw FeedError.tooLarge }
            }
        }
        data.append(contentsOf: chunk)
        if data.count > maxBytes { throw FeedError.tooLarge }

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
            let value = retryAfter?.trimmingCharacters(in: .whitespaces) ?? ""
            let seconds =
                Int(value)
                ?? parseDate(value).map { Int($0.timeIntervalSinceNow) } ?? 300
            throw FeedError.rateLimited(retryAfter: min(max(seconds, 30), 3600))
        }
        guard status == 200 else { throw FeedError.status(status) }
        if length > Int64(maxBytes) { throw FeedError.tooLarge }
    }

    private static let leading: Set<UInt8> = [0x20, 0x0A, 0x0D, 0x09, 0xEF, 0xBB, 0xBF]

    static func parse(_ data: Data) throws -> FetchResult {
        let start = data.firstIndex { !leading.contains($0) }
        let data = start.map { data[$0...] } ?? data
        var result: FetchResult
        if data.first == UInt8(ascii: "{") {
            result = try JSONFeedParser.parse(data)
        } else {
            var attempts = [parseXML(data)]
            if attempts[0]?.complete != true {
                attempts.append(repairXML(data).flatMap(parseXML))
            }
            guard
                let best = attempts.compactMap({ $0 }).max(by: {
                    $0.result.articles.count < $1.result.articles.count
                })
            else { throw FeedError.unrecognized }
            result = best.result
        }
        result.articles = uniqueLinks(result.articles)
        return result
    }

    private static func uniqueLinks(_ articles: [ParsedArticle]) -> [ParsedArticle] {
        let counts = Dictionary(articles.map { ($0.link, 1) }, uniquingKeysWith: +)
        return articles.map { article in
            guard counts[article.link, default: 0] > 1, !article.guid.isEmpty,
                article.guid != article.link,
                let fragment = article.guid.addingPercentEncoding(
                    withAllowedCharacters: .urlFragmentAllowed)
            else { return article }
            var copy = article
            copy.link += "#" + fragment
            return copy
        }
    }

    private static func parseXML(_ data: Data) -> (
        result: FetchResult, complete: Bool
    )? {
        let delegate = XMLFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        let complete = parser.parse()
        guard !delegate.title.isEmpty || !delegate.articles.isEmpty,
            complete || !delegate.articles.isEmpty
        else { return nil }
        return (
            FetchResult(title: delegate.title, articles: delegate.articles),
            complete
        )
    }

    private static let strayAmpersand =
        #/<!\[CDATA\[[\s\S]*?\]\]>|&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#[xX][0-9a-fA-F]+);)/#

    private static func repairXML(_ data: Data) -> Data? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }
        if let root = text.firstMatch(of: #/<[A-Za-z][^>]*>/#)?.output {
            var seen = Set<String>()
            let deduped = String(root).replacing(
                #/\s+xmlns:(\w+)=("[^"]*"|'[^']*')/#
            ) { match in
                seen.insert(String(match.output.1)).inserted
                    ? String(match.output.0) : ""
            }
            text = text.replacing(String(root), with: deduped, maxReplacements: 1)
        }
        let fixed = text.replacing(strayAmpersand) { match in
            match.output.hasPrefix("&") ? "&amp;" : String(match.output)
        }
        return Data(fixed.utf8)
    }
}
