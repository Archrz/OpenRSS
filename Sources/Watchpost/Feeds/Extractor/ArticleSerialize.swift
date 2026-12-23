import Foundation

extension ArticleExtractor {
    struct SerializeState {
        var seen = Set<String>()
        var cutOff = false
    }

    static func serialize(_ node: XMLNode, state: inout SerializeState)
        -> String
    {
        if state.cutOff { return "" }
        if node.kind == .text { return (node.stringValue ?? "").htmlEscaped }
        guard let element = node as? XMLElement else { return "" }
        let tag = tag(element)

        let text = element.trimmedText
        if blockTags.contains(tag), text.count <= 300, !state.seen.isEmpty,
            text.firstMatch(of: paywallPhrases) != nil
        {
            state.cutOff = true
            return ""
        }
        if tag == "p", text.count > 80, !state.seen.insert(text).inserted {
            return ""
        }

        var inner = serializeChildren(element.children ?? [], parent: tag, state: &state)
        guard allowedTags.contains(tag) else { return inner }

        switch tag {
        case "pre":
            inner.replace(#/\s*(<\/code>)?\s*$/#) { String($0.output.1 ?? "") }
            return "<pre>\(inner)</pre>"
        case "a":
            let href = safeURL(element.attribute(forName: "href")?.stringValue)
                .map { " href=\"\($0.htmlEscaped)\"" } ?? ""
            return "<a\(href)>\(inner)</a>"
        case "audio":
            guard
                let source = safeURL(
                    element.attribute(forName: "src")?.stringValue)
            else { return "" }
            return
                "<audio controls preload=\"none\" src=\"\(source.htmlEscaped)\"></audio>"
        case "img":
            guard let source = imageSource(element) else { return "" }
            let alt = element.attribute(forName: "alt")?.stringValue ?? ""
            return "<img src=\"\(source.htmlEscaped)\" alt=\"\(alt.htmlEscaped)\">"
        case _ where voidTags.contains(tag):
            return "<\(tag)>"
        default:
            return "<\(tag)>\(inner)</\(tag)>"
        }
    }

    private static let blockish: Set<String> = [
        "div", "section", "article", "main", "aside", "header", "footer", "nav",
        "center", "address", "details", "summary", "fieldset", "form", "dl", "dt",
        "dd", "p", "h1", "h2", "h3", "h4", "h5", "h6", "pre", "blockquote",
        "figure", "figcaption", "table", "thead", "tbody", "tr", "td", "th", "hr",
        "ul", "ol", "li",
    ]
    private static let wrapsRuns: Set<String> = [
        "div", "section", "article", "main", "aside", "header", "footer", "nav",
        "center", "address", "details", "fieldset", "form", "body", "html", "dd",
        "blockquote", "li", "td", "th",
    ]
    private static let leafWraps: Set<String> = [
        "div", "section", "article", "main", "aside", "header", "footer", "nav",
        "center", "address", "details", "fieldset", "form",
    ]
    private static let nestedStructures: Set<String> = ["ul", "ol", "table", "dl"]

    static func serializeChildren(
        _ nodes: [XMLNode], parent: String, state: inout SerializeState
    ) -> String {
        func isBlock(_ node: XMLNode) -> Bool {
            guard let element = node as? XMLElement else { return false }
            let name = tag(element)
            if ["li", "td", "th"].contains(parent) && nestedStructures.contains(name) {
                return false
            }
            return blockish.contains(name)
        }
        guard wrapsRuns.contains(parent),
            nodes.contains(where: isBlock) || leafWraps.contains(parent)
        else {
            return nodes.reduce(into: "") { $0 += serialize($1, state: &state) }
        }
        var output = ""
        var run = ""
        func paragraphs(_ text: String) {
            for piece in text.split(separator: #/(?:<br>\s*){2,}/#) {
                for part in sentenceLines(String(piece)) {
                    let trimmed = Self.edgeBreaks.stringByReplacingMatches(
                        in: part, range: NSRange(part.startIndex..., in: part), withTemplate: "")
                    let visible = Self.anyTag.stringByReplacingMatches(
                        in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed), withTemplate: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let marker = parent == "li" && visible.count <= 2
                        && !visible.contains { $0.isLetter || $0.isNumber }
                    if !visible.isEmpty && !marker {
                        output += "<p>\(trimmed)</p>"
                    }
                }
            }
        }
        func flush() {
            defer { run = "" }
            var cursor = run.startIndex
            for image in run.matches(of: #/<img\b[^>]*>/#) {
                paragraphs(String(run[cursor..<image.range.lowerBound]))
                output += run[image.range]
                cursor = image.range.upperBound
            }
            paragraphs(String(run[cursor...]))
        }
        for node in nodes {
            if isBlock(node) {
                flush()
                output += serialize(node, state: &state)
            } else {
                run += serialize(node, state: &state)
            }
        }
        flush()
        return output
    }

    static func imageSource(_ image: XMLElement) -> String? {
        let isTiny = ["width", "height"].contains { name in
            Int(image.attribute(forName: name)?.stringValue ?? "").map {
                $0 <= 2
            } ?? false
        }
        guard !isTiny else { return nil }

        return largestSource(image)
            ?? ["src", "data-src", "data-lazy-src", "data-original"].lazy
            .compactMap { safeURL(image.attribute(forName: $0)?.stringValue) }
            .first
    }

    static func largestSource(_ image: XMLElement) -> String? {
        let set = (image.attributes ?? []).first {
            ["srcset", "data-srcset"].contains(($0.name ?? "").lowercased())
        }?.stringValue
        let candidates = (set ?? "").split(separator: #/,\s+/#).compactMap {
            entry -> (url: String, width: Int)? in
            let parts = entry.split(
                separator: " ", omittingEmptySubsequences: true)
            guard let url = parts.first.flatMap({ safeURL(String($0)) }) else {
                return nil
            }
            let width = parts.dropFirst().first.flatMap { descriptor -> Int? in
                guard let value = Double(descriptor.dropLast()) else { return nil }
                return Int(descriptor.hasSuffix("x") ? value * 800 : value)
            }
            return (url, width ?? 0)
        }
        let fitting = candidates.filter { $0.width > 0 && $0.width <= 1600 }
        return
            (fitting.max { $0.width < $1.width }
            ?? candidates.filter { $0.width > 0 }.min { $0.width < $1.width })?
            .url
    }

    private static let edgeBreaks = try! NSRegularExpression(pattern: #"^(\s|<br>)+|(\s|<br>)+$"#)
    private static let anyTag = try! NSRegularExpression(pattern: "<[^>]+>")

    static func sentenceLines(_ text: String) -> [String] {
        guard text.contains("<br") else { return [text] }
        var lines: [String] = []
        var current = ""
        let parts = text.split(separator: #/<br>\s*/#, omittingEmptySubsequences: true)
        for (index, part) in parts.enumerated() {
            current += current.isEmpty ? String(part) : "<br>" + part
            if index == parts.count - 1 {
                lines.append(current)
                break
            }
            guard current.utf8.count >= 120 else { continue }
            let visible = current.plainText
            let endsSentence = visible.last.map { ".!?…\"”’)".contains($0) } ?? false
            if visible.count >= 120 && endsSentence && hasNoOpenTags(current) {
                lines.append(current)
                current = ""
            }
        }
        return lines
    }

    private static func hasNoOpenTags(_ html: String) -> Bool {
        ["i", "em", "b", "strong", "a", "sup", "sub", "code", "span"].allSatisfy {
            html.matches(of: try! Regex("<\($0)[\\s>]")).count
                <= html.matches(of: try! Regex("</\($0)>")).count
        }
    }

    private static func safeURL(_ raw: String?) -> String? {
        guard
            let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacing(#/^(%20)+|(%20)+$/#, with: ""),
            !value.isEmpty
        else { return nil }
        let lowered = value.lowercased()
        return ["javascript:", "data:", "vbscript:"].contains {
            lowered.hasPrefix($0)
        }
            ? nil : value
    }
}
