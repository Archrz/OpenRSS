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

        var inner = (element.children ?? []).reduce(into: "") {
            $0 += serialize($1, state: &state)
        }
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

    private static func imageSource(_ image: XMLElement) -> String? {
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

    private static func safeURL(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
            !value.isEmpty
        else { return nil }
        let lowered = value.lowercased()
        return ["javascript:", "data:", "vbscript:"].contains {
            lowered.hasPrefix($0)
        }
            ? nil : value
    }
}
