import Foundation

struct Feed: Identifiable, Hashable {
    var id: Int64
    var url: String
    var title: String
    var etag = ""
    var lastModified = ""
    var folder = ""
    var notify = false
    var fullPage = false
}
