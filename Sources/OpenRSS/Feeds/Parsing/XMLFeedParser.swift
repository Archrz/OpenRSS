import Foundation

final class XMLFeedParser: NSObject, XMLParserDelegate {
    var title = ""
    var articles: [ParsedArticle] = []
    private var path: [String] = []
    private var text = ""
    private var fields: [String: String]?

    func parser(
        _ parser: XMLParser, didStartElement name: String,
        namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        let tag = localName(name)
        path.append(tag)
        text = ""
        if tag == "item" || tag == "entry" {
            fields = [:]
        }
        if tag == "link", fields != nil, let href = attributes["href"],
            [nil, "", "alternate"].contains(attributes["rel"])
        {
            fields?["link"] = href
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
        qualifiedName: String?
    ) {
        let tag = localName(name)
        let parent = path.count >= 2 ? path[path.count - 2] : ""
        path.removeLast()
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""

        if tag == "item" || tag == "entry" {
            if let fields {
                articles.append(makeArticle(fields))
            }
            fields = nil
        } else if fields != nil {
            let key = "\(parent)/\(tag)"
            if !value.isEmpty, fields?[key] == nil {
                fields?[key] = value
            }
        } else if tag == "title", title.isEmpty,
            parent == "channel" || parent == "feed"
        {
            title = value
        }
    }

    private func localName(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    private func makeArticle(_ f: [String: String]) -> ParsedArticle {
        let rssAuthor = parseRSSAuthor(f["item/author"] ?? "")
        let date =
            f["item/pubDate"] ?? f["item/date"] ?? f["entry/published"]
            ?? f["entry/updated"]
        return ParsedArticle(
            link: f["link"] ?? f["item/link"]
                ?? [f["item/guid"], f["entry/id"]].compactMap { $0 }.first {
                    FeedURL.isWeb($0)
                } ?? "",
            title: (f["item/title"] ?? f["entry/title"] ?? "").entitiesDecoded,
            author: f["item/creator"] ?? f["author/name"] ?? rssAuthor.name,
            authorEmail: f["author/email"] ?? rssAuthor.email,
            pubDate: date.flatMap(parseDate),
            content: f["item/encoded"] ?? f["item/description"] ?? f[
                "entry/content"] ?? f[
                    "entry/summary"] ?? ""
        )
    }
}

func parseRSSAuthor(_ raw: String) -> (name: String, email: String) {
    let raw = raw.trimmingCharacters(in: .whitespaces)
    if let match = raw.firstMatch(of: #/^(.*?)\s*<([^<>\s]+@[^<>\s]+)>$/#) {
        let name = String(match.output.1).trimmingCharacters(
            in: CharacterSet(charactersIn: " \"'"))
        return (name.isEmpty ? String(match.output.2) : name, String(match.output.2))
    }
    let pattern = #"^([^\s()]+@[^\s()]+)\s*(?:\(([^)]*)\))?$"#
    guard let match = raw.firstMatch(of: try! Regex(pattern)) else {
        return (raw, "")
    }

    let email = String(match.output[1].substring ?? "")
    let name = String(match.output[2].substring ?? "").trimmingCharacters(
        in: .whitespaces)
    return (name.isEmpty ? email : name, email)
}
