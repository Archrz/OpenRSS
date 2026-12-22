import Foundation

extension ArticleExtractor {
    static func markPath(
        toHeadingMatching title: String, in root: XMLElement
    ) {
        let wanted = letters(title)
        guard !wanted.isEmpty,
            let headings = ["//h1", "//h2"].flatMap({
                (try? root.nodes(forXPath: $0)) ?? []
            }) as [XMLNode]?,
            let heading = headings.first(where: {
                letters($0.stringValue ?? "") == wanted
            })
        else { return }

        for case let element as XMLElement in sequence(
            first: heading.parent, next: { $0?.parent }
        ).compactMap({ $0 }) {
            if let mark = XMLNode.attribute(
                withName: "data-title-path", stringValue: "1") as? XMLNode
            {
                element.addAttribute(mark)
            }
        }
    }

    static func dropLaterArticles(after title: String, in root: XMLElement) {
        let wanted = letters(title)
        guard
            let headings = (try? root.nodes(forXPath: "//h1"))?.compactMap({
                $0 as? XMLElement
            }),
            let own = headings.firstIndex(where: {
                letters($0.stringValue ?? "") == wanted
            })
        else { return }
        for later in headings[(own + 1)...]
        where letters(later.stringValue ?? "") != wanted
            && letters(later.stringValue ?? "").count > 15
        {
            var top = later
            while let parent = top.parent as? XMLElement,
                parent.attribute(forName: "data-title-path") == nil
            {
                top = parent
                if tag(parent) == "aside" || paragraphLength(parent) >= minimumLength {
                    break
                }
            }
            let heading = letters(later.stringValue ?? "")
            let inside = letters(top.stringValue ?? "")
            if let found = inside.range(of: heading),
                inside.distance(from: inside.startIndex, to: found.lowerBound)
                    < 150,
                !isSectionHeading(later),
                paragraphLength(root) - paragraphLength(top) >= minimumLength
            {
                top.detach()
            }
        }
    }

    private static func isSectionHeading(_ heading: XMLElement) -> Bool {
        heading.attribute(forName: "id") != nil
            || ((try? heading.nodes(forXPath: ".//a[starts-with(@href, '#')]"))?
                .isEmpty == false)
    }

    static func isTitleHeading(_ element: XMLElement, title: String?) -> Bool {
        guard let title, tag(element) == "h1" else { return false }
        return letters(element.stringValue ?? "") == letters(title)
    }
}
