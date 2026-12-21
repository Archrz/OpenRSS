import Foundation

extension Library {
    static let opmlFeedLimit = 2000

    func importOPML(_ data: Data) async -> Int {
        await importOPMLDetailed(data).imported
    }

    func importOPMLDetailed(_ data: Data) async -> (imported: Int, skipped: Int)
    {
        let scan = OPMLReader.scan(data)
        var known = Set(feeds.map { FeedURL.key($0.url) })
        var imported = 0
        var skipped = scan.invalid
        for feed in scan.feeds {
            let key = FeedURL.key(feed.url)
            if known.contains(key) || imported >= Library.opmlFeedLimit {
                skipped += 1
                continue
            }
            known.insert(key)
            if (try? db.run(
                "INSERT OR IGNORE INTO feeds(url, title) VALUES(?, ?)",
                [feed.url, feed.title])) == nil
            {
                skipped += 1
                continue
            }
            imported += 1
            if !feed.folder.isEmpty {
                try? db.run(
                    "UPDATE feeds SET folder = ? WHERE url = ?",
                    [feed.folder, feed.url])
            }
        }
        reload()
        if imported > 0 { await refreshAll() }
        return (imported, skipped)
    }

    func exportOPML() -> String {
        OPMLReader.document(for: feeds.filter { FeedURL.isWeb($0.url) })
    }
}

enum OPMLReader {
    final class Delegate: NSObject, XMLParserDelegate {
        var found: [(url: String, title: String, folder: String)] = []
        var invalid = 0
        private var folders: [String] = []

        func parser(
            _ parser: XMLParser, didStartElement name: String,
            namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String]
        ) {
            guard name.lowercased() == "outline" else { return }
            let attributes = attributes.reduce(into: [String: String]()) {
                $0[$1.key.lowercased()] = $1.value
            }
            let label = attributes["title"] ?? attributes["text"] ?? ""
            if let url = attributes["xmlurl"], !url.isEmpty {
                guard FeedURL.isWeb(url) else {
                    invalid += 1
                    folders.append("")
                    return
                }
                if found.count >= OPMLReader.parseLimit {
                    parser.abortParsing()
                }
                found.append(
                    (
                        url, label.isEmpty ? url : label,
                        folders.first { !$0.isEmpty } ?? ""
                    ))
                folders.append("")
            } else {
                folders.append(label)
            }
        }

        func parser(
            _ parser: XMLParser, didEndElement name: String,
            namespaceURI: String?, qualifiedName: String?
        ) {
            if name == "outline" { _ = folders.popLast() }
        }
    }

    static let parseLimit = 20000

    static func scan(_ data: Data) -> (
        feeds: [(url: String, title: String, folder: String)], invalid: Int
    ) {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return (delegate.found, delegate.invalid)
    }

    static func document(for feeds: [Feed]) -> String {
        func outline(_ feed: Feed, indent: String) -> String {
            "\(indent)<outline type=\"rss\" text=\"\(feed.title.htmlEscaped)\" title=\"\(feed.title.htmlEscaped)\" xmlUrl=\"\(feed.url.htmlEscaped)\"/>"
        }
        let loose = feeds.filter { $0.folder.isEmpty }.map {
            outline($0, indent: "    ")
        }
        let grouped = Dictionary(
            grouping: feeds.filter { !$0.folder.isEmpty }, by: \.folder)
        let folders = grouped.keys.sorted().map { name in
            let label = name.htmlEscaped
            let inner = (grouped[name] ?? []).map {
                outline($0, indent: "      ")
            }
            return
                (["    <outline text=\"\(label)\" title=\"\(label)\">"] + inner
                + ["    </outline>"])
                .joined(separator: "\n")
        }
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <opml version="2.0">
              <head><title>Watchpost subscriptions</title></head>
              <body>
            \((loose + folders).joined(separator: "\n"))
              </body>
            </opml>
            """
    }
}
