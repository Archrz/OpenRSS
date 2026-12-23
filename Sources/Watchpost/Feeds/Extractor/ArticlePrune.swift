import Foundation

extension ArticleExtractor {
    static func prune(_ element: XMLElement, title: String?) {
        for index in stride(from: element.childCount - 1, through: 0, by: -1) {
            guard let child = element.child(at: index) as? XMLElement else {
                continue
            }
            if isNoise(child) || isTitleHeading(child, title: title) {
                element.removeChild(at: index)
            } else if tag(child) != "pre" {
                prune(child, title: title)
            }
        }
    }

    private enum Limit {
        static let form = 1200
        static let structural = 1200
        static let labelled = 1200
        static let ownTitleShare = 4
        static let noSnippet = 1500
        static let linkDenseText = 20
        static let linkDenseParagraphs = 300
        static let linkShare = 0.6
        static let introHeader = 60
        static let newsletter = 300
    }

    private static let textRules:
        [(name: String, limit: Int, matches: (String) -> Bool)] = [
            ("boilerplate opener", 400, { boilerplateICU.found(in: $0, anchored: true) }),
            ("promo or subscribe phrase", 1000, { junkPhrasesICU.found(in: $0) }),
            ("access notice", 300, { accessPhrasesICU.found(in: $0) }),
            ("author bio", 1200, { authorBioICU.found(in: $0) }),
        ]

    private static func isNoise(_ element: XMLElement) -> Bool {
        let tag = tag(element)
        switch tag {
        case "form": return isNoisyForm(element)
        case _ where droppedTags.contains(tag): return true
        case _ where keptTags.contains(tag): return false
        default: break
        }
        if isHiddenByPage(element) { return true }
        switch tag {
        case "header" where isIntroHeader(element): return false
        case _ where structuralTags.contains(tag):
            return paragraphLength(element) < Limit.structural
        default:
            return isLabelledNoise(element)
                || isShortBoilerplate(element, tag: tag)
        }
    }

    private static func isNoisyForm(_ element: XMLElement) -> Bool {
        let action = element.attribute(forName: "action")?.stringValue ?? ""
        switch action.range(
            of: "comment|login|search|subscribe|newsletter|signup|reply",
            options: [.regularExpression, .caseInsensitive])
        {
        case .some: return true
        case .none:
            let own = paragraphLength(element)
            let page =
                element.rootDocument?.rootElement().map(paragraphLength) ?? 0
            return own * 10 < page * 7 || own < Limit.form
        }
    }

    static func isIntroHeader(_ element: XMLElement) -> Bool {
        keepIntroHeader && paragraphLength(element) >= Limit.introHeader
            && sequence(first: element.parent, next: { $0?.parent })
                .contains {
                    ($0 as? XMLElement).map { tag($0) == "article" } ?? false
                }
    }

    private static func isLabelledNoise(_ element: XMLElement) -> Bool {
        let classes = (element.attribute(forName: "class")?.stringValue ?? "")
            .split(separator: " ")
            .filter { !$0.hasPrefix("category-") && !$0.hasPrefix("tag-") }
            .joined(separator: " ")
        let label =
            (classes + " "
            + (element.attribute(forName: "id")?.stringValue ?? ""))
            .lowercased()
        let words = Set(
            label.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let onlyNewsletter =
            words.intersection(noiseWords) == ["newsletter"]
            && element.trimmedText.count > Limit.newsletter
        let labelled =
            (!words.isDisjoint(with: noiseWords) && !onlyNewsletter)
            || (noiseFragments.contains(where: label.contains)
                && !label.contains("hyperlink"))
        guard labelled else { return false }
        if words.isDisjoint(with: noiseWords), element.trimmedText.count >= 200,
            linkDensity(element) < 0.4,
            (try? element.nodes(forXPath: ".//h2|.//h3|.//h4"))?.isEmpty
                == false
        {
            return false
        }
        let ownsTitle = element.attribute(forName: "data-title-path") != nil
        let paragraphs = paragraphLength(element)
        let holdsPage =
            (minimumLength..<Limit.labelled).contains(paragraphs)
            && paragraphs * 10
                >= (element.rootDocument?.rootElement().map(paragraphLength)
                    ?? 0) * 7
        let small =
            paragraphs < Limit.labelled && !holdsPage
            && (!ownsTitle
                || paragraphs * Limit.ownTitleShare < element.trimmedText.count)
        let comments =
            !words.isDisjoint(with: ["comments", "comment"]) && !ownsTitle
        return small || comments
    }

    private final class TextRuleMemo: @unchecked Sendable {
        private let lock = NSLock()
        private var results: [String: Bool] = [:]

        func value(for text: String, compute: () -> Bool) -> Bool {
            lock.lock()
            let known = results[text]
            lock.unlock()
            if let known { return known }
            let value = compute()
            lock.lock()
            if results.count > 20_000 { results.removeAll() }
            results[text] = value
            lock.unlock()
            return value
        }
    }

    private static let textRuleMemo = TextRuleMemo()
    private static let longestTextRule = textRules.map(\.limit).max() ?? 0

    private static func isShortBoilerplate(_ element: XMLElement, tag: String) -> Bool {
        let text = element.trimmedText
        let count = text.count
        return (element.attribute(forName: "data-nosnippet") != nil
            && count <= Limit.noSnippet)
            || (blockTags.contains(tag) && count > Limit.linkDenseText
                && linkDensity(element) > Limit.linkShare
                && paragraphLength(element) < Limit.linkDenseParagraphs)
            || (count <= longestTextRule
                && textRuleMemo.value(for: text) {
                    textRules.contains { count <= $0.limit && $0.matches(text) }
                })
    }

    static func isStreamedSegment(_ element: XMLElement) -> Bool {
        (element.attribute(forName: "id")?.stringValue ?? "")
            .range(of: #"^S:\d+$"#, options: .regularExpression) != nil
    }

    private static func isHiddenByPage(_ element: XMLElement) -> Bool {
        if showStreamedSegments && isStreamedSegment(element) { return false }
        let style = element.attribute(forName: "style")?.stringValue ?? ""
        return ["hidden", "x-cloak"].contains {
            element.attribute(forName: $0) != nil
        }
            || element.attribute(forName: "aria-hidden")?.stringValue == "true"
            || style.range(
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

extension NSRegularExpression {
    func found(in text: String, anchored: Bool = false) -> Bool {
        firstMatch(
            in: text, options: anchored ? [.anchored] : [],
            range: NSRange(text.startIndex..., in: text)) != nil
    }
}
