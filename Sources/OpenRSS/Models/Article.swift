import Foundation

struct Article: Identifiable, Hashable {
    var id: Int64
    var feedTitle: String
    var link: String
    var title: String
    var author: String
    var pubDate: Date?
    var summary: String
    var read: Bool
    var starred: Bool

    static let columns =
        "a.id, f.title, a.link, a.title, a.author, a.pub_date, a.summary, a.read, a.starred"
}

extension Article {
    init(row: Row) {
        id = row.int(0)
        feedTitle = row.text(1)
        link = row.text(2)
        title = row.text(3)
        author = row.text(4)
        pubDate = row.date(5)
        summary = row.text(6)
        read = row.int(7) != 0
        starred = row.int(8) != 0
    }
}
