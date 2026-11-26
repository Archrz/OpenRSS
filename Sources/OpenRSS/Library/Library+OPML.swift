import Foundation

extension Library {
    func importOPML(_ data: Data) async -> Int {
        let urls = OPMLReader.feedURLs(in: data)
        for url in urls {
            try? db.run("INSERT OR IGNORE INTO feeds(url, title) VALUES(?, ?)", [url.url, url.title])
        }
        reload()
        await refreshAll()
        return urls.count
    }

    func exportOPML() -> String {
        OPMLReader.document(for: feeds)
    }
}

enum OPMLReader {
    final class Delegate: NSObject, XMLParserDelegate {
        var found: [(url: String, title: String)] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            guard name == "outline", let url = attributes["xmlUrl"], !url.isEmpty else { return }
            found.append((url, attributes["title"] ?? attributes["text"] ?? url))
        }
    }

    static func feedURLs(in data: Data) -> [(url: String, title: String)] {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.found
    }

    static func document(for feeds: [Feed]) -> String {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        let outlines = feeds.map {
            "      <outline type=\"rss\" text=\"\(escape($0.title))\" title=\"\(escape($0.title))\" xmlUrl=\"\(escape($0.url))\"/>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <opml version="2.0">
          <head><title>OpenRSS subscriptions</title></head>
          <body>
            <outline text="Feeds" title="Feeds">
        \(outlines)
            </outline>
          </body>
        </opml>
        """
    }
}
