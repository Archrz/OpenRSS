import Foundation

final class XMLFeedParser: NSObject, XMLParserDelegate {
    var title = ""
    var articles: [ParsedArticle] = []
    private var path: [String] = []
    private var text = ""
    private var fields: [String: String]?
    private var raw: String?
    private var rawDepth = 0

    func parser(
        _ parser: XMLParser, didStartElement name: String,
        namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        let tag = localName(name, parent: path.last ?? "")
        if raw != nil {
            let attrs = attributes.map { " \($0.key)=\"\($0.value.htmlEscaped)\"" }
                .joined()
            raw? += "<\(tag)\(attrs)>"
            rawDepth += 1
            return
        }
        path.append(tag)
        text = ""
        let isImage =
            ["enclosure", "thumbnail", "content"].contains(tag)
            && (tag == "thumbnail" || attributes["type"]?.hasPrefix("image") == true
                || attributes["medium"] == "image")
        if isImage, fields != nil, fields?["image"] == nil,
            let url = attributes["url"], FeedURL.isWeb(url)
        {
            fields?["image"] = url
        }
        if fields != nil, attributes["type"] == "xhtml",
            ["content", "summary", "title"].contains(tag)
        {
            raw = ""
            return
        }
        switch tag {
        case "item", "entry":
            fields = [:]
        case "link" where fields != nil:
            if let href = attributes["href"],
                [nil, "", "alternate"].contains(attributes["rel"])
            {
                fields?["link"] = href
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if raw != nil { raw? += string.htmlEscaped } else { text += string }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        let chunk = String(decoding: CDATABlock, as: UTF8.self)
        if raw != nil { raw? += chunk.htmlEscaped } else { text += chunk }
    }

    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
        qualifiedName: String?
    ) {
        let tag = localName(
            name, parent: path.count >= 2 ? path[path.count - 2] : "")
        if rawDepth > 0 {
            raw? += "</\(tag)>"
            rawDepth -= 1
            return
        }
        let parent = path.count >= 2 ? path[path.count - 2] : ""
        path.removeLast()
        let value = (raw ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        raw = nil
        text = ""

        switch tag {
        case "item", "entry":
            if let fields {
                articles.append(makeArticle(fields))
            }
            fields = nil
        case _ where fields != nil:
            let key = "\(parent)/\(tag)"
            if !value.isEmpty, fields?[key] == nil {
                fields?[key] = value
            }
        case "title" where title.isEmpty && (parent == "channel" || parent == "feed"):
            title = value
        default:
            break
        }
    }

    private func localName(_ name: String, parent: String) -> String {
        let local = name.split(separator: ":").last.map(String.init) ?? name
        let mediaText = name.hasPrefix("media:") && parent != "group"
            && ["description", "title"].contains(local)
        return mediaText ? "media_" + local : local
    }

    private func makeArticle(_ f: [String: String]) -> ParsedArticle {
        let rssAuthor = parseRSSAuthor(f["item/author"] ?? "")
        let date =
            f["item/pubDate"] ?? f["item/date"] ?? f["entry/published"]
            ?? f["entry/updated"] ?? f["item/updated"] ?? f["item/modified"]
        return ParsedArticle(
            link: f["link"] ?? f["item/link"]
                ?? [f["item/guid"], f["entry/id"]].compactMap { $0 }.first {
                    FeedURL.isWeb($0)
                } ?? "",
            title: (f["item/title"] ?? f["entry/title"] ?? "").cleanedTitle,
            author: f["item/creator"] ?? f["author/name"] ?? rssAuthor.name,
            authorEmail: f["author/email"] ?? rssAuthor.email,
            pubDate: date.flatMap(parseDate),
            content: f["item/encoded"] ?? f["item/description"] ?? f[
                "entry/content"] ?? f["entry/summary"] ?? f["item/summary"]
                ?? f["group/description"]
                ?? f["image"].map { "<img src=\"\($0.htmlEscaped)\">" } ?? "",
            guid: f["item/guid"] ?? f["entry/id"] ?? ""
        )
    }
}

private let emailInBrackets = #/^(.*?)\s*<([^<>\s]+@[^<>\s]+)>$/#
private let emailThenName = try! Regex(#"^([^\s()]+@[^\s()]+)\s*(?:\(([^)]*)\))?$"#)

func parseRSSAuthor(_ raw: String) -> (name: String, email: String) {
    let raw = raw.trimmingCharacters(in: .whitespaces)
    if let match = raw.firstMatch(of: emailInBrackets) {
        let name = String(match.output.1).trimmingCharacters(
            in: CharacterSet(charactersIn: " \"'"))
        return (name.isEmpty ? String(match.output.2) : name, String(match.output.2))
    }
    guard let match = raw.firstMatch(of: emailThenName) else {
        return (raw, "")
    }

    let email = String(match.output[1].substring ?? "")
    let name = String(match.output[2].substring ?? "").trimmingCharacters(
        in: .whitespaces)
    return (name.isEmpty ? email : name, email)
}
