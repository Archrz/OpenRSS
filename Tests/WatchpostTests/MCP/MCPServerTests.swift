import SQLite3
import XCTest

@testable import Watchpost

private final class Client {
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    private var buffer = Data()
    private var next = 0

    init(binary: URL, database: URL) throws {
        process.executableURL = binary
        process.environment = ["WATCHPOST_DB": database.path]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        _ = call("initialize", ["protocolVersion": "2025-03-26"])
    }

    func call(_ method: String, _ params: [String: Any] = [:]) -> [String: Any] {
        next += 1
        let message: [String: Any] = [
            "jsonrpc": "2.0", "id": next, "method": method, "params": params,
        ]
        var line = try! JSONSerialization.data(withJSONObject: message)
        line.append(10)
        input.fileHandleForWriting.write(line)
        while !buffer.contains(10) {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { return [:] }
            buffer.append(chunk)
        }
        let end = buffer.firstIndex(of: 10)!
        let reply = buffer[..<end]
        buffer.removeSubrange(...end)
        return try! JSONSerialization.jsonObject(with: reply) as! [String: Any]
    }

    func tool(_ name: String, _ arguments: [String: Any]) -> [String: Any] {
        let result =
            call("tools/call", ["name": name, "arguments": arguments])["result"]
            as! [String: Any]
        let content = (result["content"] as! [[String: Any]])[0]["text"] as! String
        return try! JSONSerialization.jsonObject(with: Data(content.utf8)) as! [String: Any]
    }

    deinit {
        input.fileHandleForWriting.closeFile()
        process.waitUntilExit()
    }
}

private func article(
    _ link: String, _ title: String, _ body: String, hoursAgo: Double = 1
) -> ParsedArticle {
    ParsedArticle(
        link: link, title: title, author: "", authorEmail: "",
        pubDate: Date().addingTimeInterval(-hoursAgo * 3600),
        content: "<p>\(body)</p>")
}

@MainActor
final class MCPServerTests: XCTestCase {
    private func start() async throws -> (Client, Library) {
        let binary = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
            .appendingPathComponent("watchpost-mcp")
        try XCTSkipUnless(
            FileManager.default.fileExists(atPath: binary.path), "server not built")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let database = dir.appendingPathComponent("a.db")
        let shared = article(
            "https://news.test/story?utm_source=x",
            "Hackers exploit eight Mitel MiCollab flaws in the wild",
            "CVE-2026-1111 and CVE-2026-2222 are exploited")
        let library = Library(databaseURL: database) { feed in
            switch feed.url {
            case "https://a.test/feed":
                return FetchResult(
                    title: "Alpha",
                    articles: [
                        shared,
                        article(
                            "https://a.test/2", "Android patch fixes CVE-2026-3333",
                            "An android flaw CVE-2026-3333 was fixed"),
                        article(
                            "https://a.test/old", "Old android news",
                            "android and CVE-2026-4444", hoursAgo: 24 * 40),
                    ])
            default:
                return FetchResult(
                    title: "Beta",
                    articles: [
                        article(
                            "https://www.news.test/story/", shared.title,
                            "CVE-2026-1111 and CVE-2026-2222 are exploited"),
                        article("https://b.test/1", "Cooking pasta", "no cves here"),
                    ])
            }
        }
        _ = await library.addFeed("https://a.test/feed")
        _ = await library.addFeed("https://b.test/feed")
        library.setStarred(
            library.articles.first { $0.title == "Cooking pasta" }!.id, true)
        return (try Client(binary: binary, database: database), library)
    }

    func testServerIsUsefulToAnAIClient() async throws {
        let (client, library) = try await start()
        withExtendedLifetime(library) {}

        let listed = client.call("tools/list")["result"] as! [String: Any]
        let names = (listed["tools"] as! [[String: Any]]).map { $0["name"] as! String }
        XCTAssertEqual(names, ["search", "read", "count"])
        for tool in listed["tools"] as! [[String: Any]] {
            let hints = tool["annotations"] as! [String: Any]
            XCTAssertEqual(hints["readOnlyHint"] as? Bool, true)
            XCTAssertEqual(hints["destructiveHint"] as? Bool, false)
            XCTAssertNotNil(tool["title"])
            XCTAssertEqual((tool["outputSchema"] as? [String: Any])?["type"] as? String, "object")
        }
        let raw = client.call("tools/call", ["name": "search", "arguments": ["query": "android"]])["result"] as! [String: Any]
        XCTAssertNotNil((raw["structuredContent"] as? [String: Any])?["articles"])
        let failed = client.call("tools/call", ["name": "count", "arguments": ["pattern": "("]])["result"] as! [String: Any]
        XCTAssertEqual(failed["isError"] as? Bool, true)
        XCTAssertNil(failed["structuredContent"])

        let found = client.tool("search", ["query": "mitel micollab"])
        let articles = found["articles"] as! [[String: Any]]
        XCTAssertEqual(articles.count, 1)
        XCTAssertEqual(articles[0]["copies"] as? Int, 2)
        XCTAssertEqual(articles[0]["also_in"] as? [String], ["Beta"])
        XCTAssertEqual(articles[0]["in_title"] as? Bool, true)
        let bodyOnly = client.tool("search", ["query": "cves"])["articles"] as! [[String: Any]]
        XCTAssertEqual(bodyOnly.first?["in_title"] as? Bool, false)
        XCTAssertNil(client.tool("search", ["query": "is:unread"])["articles"].flatMap { ($0 as! [[String: Any]]).first?["in_title"] })

        let recent = client.tool("search", ["query": "android after:7d"])["articles"] as! [[String: Any]]
        XCTAssertEqual(recent.map { $0["title"] as! String }, ["Android patch fixes CVE-2026-3333"])
        let old = client.tool("search", ["query": "android before:7d"])["articles"] as! [[String: Any]]
        XCTAssertEqual(old.map { $0["title"] as! String }, ["Old android news"])
        let starred = client.tool("search", ["query": "is:starred"])["articles"] as! [[String: Any]]
        XCTAssertEqual(starred.map { $0["title"] as! String }, ["Cooking pasta"])
        let excluded = client.tool("search", ["query": "android -patch"])["articles"] as! [[String: Any]]
        XCTAssertEqual(excluded.map { $0["title"] as! String }, ["Old android news"])
        let both = client.tool("search", ["query": "android+cve"])["articles"] as! [[String: Any]]
        XCTAssertEqual(both.count, 2)

        let newest = client.tool("search", ["query": "android", "sort": "newest"])["articles"] as! [[String: Any]]
        XCTAssertEqual(
            newest.map { $0["title"] as! String },
            ["Android patch fixes CVE-2026-3333", "Old android news"])

        let mixed = client.tool("search", ["query": "cve", "sort": "newest"])["articles"] as! [[String: Any]]
        let flags = mixed.compactMap { $0["in_title"] as? Bool }
        XCTAssertEqual(flags, flags.sorted { $0 && !$1 })
        XCTAssertTrue(flags.contains(true) && flags.contains(false))

        let typo = client.tool("search", ["query": "andriod"])
        XCTAssertEqual(typo["corrected_to"] as? String, "android")

        let counted = client.tool("count", ["pattern": #"CVE-\d{4}-\d{4}"#])
        XCTAssertEqual(counted["articles_scanned"] as? Int, 5)
        XCTAssertEqual(counted["stories_scanned"] as? Int, 4)
        XCTAssertEqual(counted["stories_with_matches"] as? Int, 3)
        XCTAssertEqual(counted["unique_matches"] as? Int, 4)
        let top = counted["top"] as! [[String: Any]]
        XCTAssertEqual(top[0]["stories"] as? Int, 1)
        XCTAssertNotNil(top[0]["context"])
        let limited = client.tool("count", ["pattern": #"CVE-\d{4}-\d{4}"#, "limit": 2])
        XCTAssertEqual((limited["top"] as! [[String: Any]]).count, 2)

        let id = articles[0]["id"] as! Int
        let read = client.tool("read", ["ids": [id, 999_999], "max_chars": 200, "find": "CVE-\\d+-\\d+"])
        let entries = read["articles"] as! [[String: Any]]
        XCTAssertEqual(entries[0]["truncated"] as? Bool, false)
        XCTAssertEqual((entries[0]["excerpts"] as! [String]).count, 2)
        XCTAssertNotNil(entries[1]["error"])

        let page = client.tool("search", ["limit": 1])
        XCTAssertEqual(page["next_offset"] as? Int, 1)
        XCTAssertTrue((client.tool("search", ["query": "x", "limit": 5, "offset": 99])["articles"] as! [[String: Any]]).isEmpty)
        XCTAssertNotNil(client.tool("count", ["pattern": "("])["error"])
        XCTAssertNotNil(client.tool("read", [:])["error"])
        XCTAssertNotNil(client.call("nope")["error"])
    }
}
