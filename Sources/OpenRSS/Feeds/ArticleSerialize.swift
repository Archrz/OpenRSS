import Foundation

extension ArticleExtractor {
    struct SerializeState {
        var seen = Set<String>()
        var cutOff = false
    }

    private static func serialize(_ node: XMLNode, seen: inout Set<String>) -> String {
        if node.kind == .text { return escape(node.stringValue ?? "") }
        guard let element = node as? XMLElement else { return "" }
        let tag = tag(element)

        if tag == "p" {
            let text = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count > 80, !seen.insert(text).inserted { return "" }
        }
        var inner = ""
        for child in element.children ?? [] {
            inner += serialize(child, seen: &seen)
        }
        guard allowedTags.contains(tag) else { return inner }

        var attributes = ""
        if tag == "a", let href = safeURL(element.attribute(forName: "href")?.stringValue) {
            attributes = " href=\"\(escape(href))\""
        }
        if tag == "img" {
            guard let source = imageSource(element) else { return "" }
            attributes = " src=\"\(escape(source))\" alt=\"\(escape(element.attribute(forName: "alt")?.stringValue ?? ""))\""
        }
        return voidTags.contains(tag) ? "<\(tag)\(attributes)>" : "<\(tag)\(attributes)>\(inner)</\(tag)>"
    }

    private static func imageSource(_ image: XMLElement) -> String? {
        let isTiny = ["width", "height"].contains { name in
            Int(image.attribute(forName: name)?.stringValue ?? "").map {
                $0 <= 2
            } ?? false
        }
        guard !isTiny else { return nil }

        return ["src", "data-src", "data-lazy-src", "data-original"].lazy
            .compactMap { safeURL(image.attribute(forName: $0)?.stringValue) }
            .first
    }

    private static func safeURL(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        let lowered = value.lowercased()
        return ["javascript:", "data:", "vbscript:"].contains { lowered.hasPrefix($0) } ? nil : value
}
