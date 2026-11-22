import Foundation

struct Article: Identifiable, Hashable {
    var id: Int64
    var feedID: Int64
    var feedTitle: String
    var link: String
    var title: String
    var author: String
    var pubDate: Date?
    var summary: String
    var read: Bool

    static let columns = "a.id, a.feed_id, f.title, a.link, a.title, a.author, a.pub_date, a.summary, a.read"
}

extension Article {
    init(row: Row) {
        id = row.int(0)
        feedID = row.int(1)
        feedTitle = row.text(2)
        link = row.text(3)
        title = row.text(4)
        author = row.text(5)
        pubDate = row.date(6)
        summary = row.text(7)
        read = row.int(8) != 0
    }
}
