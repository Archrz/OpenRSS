import Foundation

extension ArticleExtractor {
    static func prune(_ element: XMLElement, title: String?) {
        for index in stride(from: element.childCount - 1, through: 0, by: -1) {
            guard let child = element.child(at: index) as? XMLElement else {
                continue
            }
            if isNoise(child) || isTitleHeading(child, title: title) {
                element.removeChild(at: index)
            } else {
                prune(child, title: title)
            }
        }
    }

    private static func isNoise(_ element: XMLElement) -> Bool {
        let tag = tag(element)
        if tag == "form" {
            let action = element.attribute(forName: "action")?.stringValue ?? ""
            if action.range(
                of: "comment|login|search|subscribe|newsletter|signup|reply",
                options: [.regularExpression, .caseInsensitive]) != nil
            {
                return true
            }
            let page = element.rootDocument?.rootElement().map(paragraphLength)
            return paragraphLength(element) * 10 < (page ?? 0) * 7
                || paragraphLength(element) < 1200
        }
        if droppedTags.contains(tag) { return true }
        if keptTags.contains(tag) { return false }
        if isHiddenByPage(element) { return true }
        if tag == "header", keepIntroHeader, paragraphLength(element) >= 60,
            sequence(first: element.parent, next: { $0?.parent })
                .contains(where: {
                    ($0 as? XMLElement).map { self.tag($0) == "article" } ?? false
                })
        {
            return false
        }
        if structuralTags.contains(tag) {
            return paragraphLength(element) < 1200
        }

        let classes = (element.attribute(forName: "class")?.stringValue ?? "")
            .split(separator: " ")
            .filter { !$0.hasPrefix("category-") && !$0.hasPrefix("tag-") }
            .joined(separator: " ")
        let label =
            (classes + " " + (element.attribute(forName: "id")?.stringValue ?? ""))
            .lowercased()
        let words = Set(
            label.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let onlyNewsletter =
            words.intersection(noiseWords) == ["newsletter"]
            && element.trimmedText.count > 300
        let labelled =
            (!words.isDisjoint(with: noiseWords) && !onlyNewsletter)
            || (noiseFragments.contains(where: label.contains)
                && !label.contains("hyperlink"))
        if labelled
            && (paragraphLength(element) < 1200
                && (element.attribute(forName: "data-title-path") == nil
                    || paragraphLength(element) * 4 < element.trimmedText.count)
                || (!words.isDisjoint(with: ["comments", "comment"])
                    && element.attribute(forName: "data-title-path") == nil))
        {
            return true
        }

        let text = element.trimmedText
        if element.attribute(forName: "data-nosnippet") != nil,
            text.count <= 1500
        {
            return true
        }
        if text.count <= 400, text.prefixMatch(of: boilerplate) != nil {
            return true
        }
        if blockTags.contains(tag), text.count > 20, linkDensity(element) > 0.6,
            paragraphLength(element) < 300
        {
            return true
        }
        if text.count <= 1000, text.firstMatch(of: junkPhrases) != nil {
            return true
        }
        if text.count <= 300, text.firstMatch(of: accessPhrases) != nil {
            return true
        }
        return text.count <= 1200 && text.firstMatch(of: authorBio) != nil
    }

    private static func isHiddenByPage(_ element: XMLElement) -> Bool {
        func has(_ name: String) -> Bool {
            element.attribute(forName: name) != nil
        }
        if has("hidden") || has("x-cloak") { return true }
        if element.attribute(forName: "aria-hidden")?.stringValue == "true" {
            return true
        }
        let style = element.attribute(forName: "style")?.stringValue ?? ""
        return style.range(
            of: #"display\s*:\s*none"#, options: .regularExpression) != nil
    }

    private static func linkDensity(_ element: XMLElement) -> Double {
        func measure(_ node: XMLNode, insideLink: Bool) -> (
            total: Int, linked: Int
        ) {
            guard let element = node as? XMLElement else {
                let length = node.trimmedText.count
                return (length, insideLink ? length : 0)
            }
            let isLink = insideLink || tag(element) == "a"
            return (element.children ?? []).reduce((0, 0)) { sum, child in
                let part = measure(child, insideLink: isLink)
                return (sum.0 + part.total, sum.1 + part.linked)
            }
        }
        let result = measure(element, insideLink: false)
        return result.total == 0
            ? 0 : Double(result.linked) / Double(result.total)
    }
}
