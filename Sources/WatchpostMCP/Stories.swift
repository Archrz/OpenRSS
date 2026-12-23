import Foundation
import SearchSyntax

func canonical(_ link: String) -> String {
    guard var parts = URLComponents(string: link) else {
        return link.lowercased()
    }
    parts.queryItems = parts.queryItems?.filter {
        !($0.name.hasPrefix("utm_")
            || ["fbclid", "gclid", "ref", "ref_src"].contains($0.name))
    }
    if parts.queryItems?.isEmpty == true { parts.queryItems = nil }
    var host = (parts.host ?? "").lowercased()
    if host.hasPrefix("www.") { host.removeFirst(4) }
    return host
        + parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        + (parts.query.map { "?" + $0 } ?? "")
}

struct Stories {
    private var byLink: [String: Int] = [:]
    private var byTitle: [String: Int] = [:]
    private var count = 0

    mutating func id(link: String, title: String) -> Int {
        let linkKey = canonical(link)
        let titleKey = normalizeForSearch(title)
        let useTitle = titleKey.count >= 25
        var story = byLink[linkKey] ?? (useTitle ? byTitle[titleKey] : nil)
        if story == nil {
            count += 1
            story = count
        }
        byLink[linkKey] = story
        if useTitle { byTitle[titleKey] = story }
        return story!
    }
}
