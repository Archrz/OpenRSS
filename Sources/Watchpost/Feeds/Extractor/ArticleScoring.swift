import Foundation

extension ArticleExtractor {
    typealias Scored = (element: XMLElement, score: Int)

    static func paragraphLength(_ element: XMLElement) -> Int {
        var scores: [Scored] = []
        return score(element, into: &scores)
    }

    static func score(_ node: XMLNode, into scores: inout [Scored]) -> Int {
        guard let element = node as? XMLElement else { return 0 }
        var total = (element.children ?? []).reduce(0) {
            $0 + score($1, into: &scores)
        }
        if element.name?.lowercased() == "p" {
            let length = element.trimmedText.count
            total += length > 40 ? length : 0
        } else {
            let own = (element.children ?? []).filter { $0.kind == .text }
                .reduce(0) { $0 + $1.trimmedText.count }
            if own >= 200 { total += own }
        }
        scores.append((element, total))
        return total
    }

    static func scoresInsideArticle(_ scores: [Scored]) -> [Scored] {
        let floor = max(minimumLength, (scores.map(\.score).max() ?? 0) / 2)
        let marked = scores.filter {
            $0.element.attribute(forName: "data-title-path") != nil
                && $0.score >= floor
        }
        guard
            let anchor = marked.max(by: { $0.element.level < $1.element.level }
            )?.element
        else {
            return scores
        }

        return scores.filter { entry in
            sequence(first: entry.element as XMLNode, next: \.parent).contains {
                $0 === anchor
            }
        }
    }

    static func bestContainer(in scores: [Scored]) -> XMLElement? {
        let containers = scores.filter {
            containerTags.contains(tag($0.element))
        }
        guard let top = containers.map(\.score).max(), top >= minimumLength
        else { return nil }

        let strong = containers.filter { Double($0.score) >= Double(top) * 0.8 }
        let articles = strong.filter { tag($0.element) == "article" }
        return (articles.isEmpty ? strong : articles).max {
            $0.element.level < $1.element.level
        }?.element
    }
}
