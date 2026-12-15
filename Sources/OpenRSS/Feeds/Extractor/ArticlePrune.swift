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

    private static func isTitleHeading(_ element: XMLElement, title: String?) -> Bool {
        guard let title, tag(element) == "h1" else { return false }
        return letters(element.stringValue ?? "") == letters(title)
    }

    private static func isNoise(_ element: XMLElement) -> Bool {
        let tag = tag(element)
        if droppedTags.contains(tag) { return true }
        if keptTags.contains(tag) { return false }
        if structuralTags.contains(tag) { return paragraphLength(element) < 1200 }

        let label = (element.attribute(forName: "class")?.stringValue ?? "") + " " + (element.attribute(forName: "id")?.stringValue ?? "")
        let words = Set(label.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if !words.isDisjoint(with: noiseWords) && paragraphLength(element) < 1200 { return true }

        let text = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count <= 400, text.prefixMatch(of: boilerplate) != nil { return true }
        return text.count <= 1000 && text.firstMatch(of: junkPhrases) != nil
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
