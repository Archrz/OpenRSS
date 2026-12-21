import Foundation

extension Notification.Name {
    static let focusSearch = Notification.Name("Watchpost.focusSearch")
}

func idsAbove(_ ids: [Int64], of id: Int64) -> [Int64] {
    ids.firstIndex(of: id).map { Array(ids[..<$0]) } ?? []
}

func idsBelow(_ ids: [Int64], of id: Int64) -> [Int64] {
    ids.firstIndex(of: id).map { Array(ids[($0 + 1)...]) } ?? []
}

func nextUnread(in articles: [Article], after id: Int64?) -> Article? {
    let start =
        id.flatMap { id in articles.firstIndex { $0.id == id } }.map { $0 + 1 }
        ?? 0
    return articles[start...].first { !$0.read }
}

func timeLabel(
    _ date: Date, now: Date = Date(), calendar: Calendar = .current,
    locale: Locale = .current
) -> String {
    guard calendar.isDate(date, inSameDayAs: now) else {
        return date.formatted(
            .dateTime.month(.abbreviated).day().locale(locale))
    }
    let seconds = Int(now.timeIntervalSince(date))
    if seconds < 60 { return "now" }
    if seconds < 3600 { return "\(seconds / 60)m" }
    return "\(seconds / 3600)h"
}

enum SortOrder {
    static func isOldestFirst(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: Prefs.sortOrderKey) == "oldest"
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
