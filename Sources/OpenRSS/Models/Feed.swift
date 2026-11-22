import Foundation

struct Feed: Identifiable, Hashable {
    var id: Int64
    var url: String
    var title: String
    var siteURL = ""
    var etag = ""
    var lastModified = ""
}
