import AppKit
import SwiftUI

struct ReaderView: View {
    @Environment(Library.self) private var library
    @State private var html: String?

    var body: some View {
        if let id = library.selectedArticle, let full = library.fullArticle(id) {
            Group {
                if let html {
                    ArticleWebView(article: full.article, authorLine: full.authorLine, html: html)
                } else {
                    ProgressView("Loading article…")
                }
            }
            .id(id)
            .task(id: id) {
                html = nil
                html = await library.readableContent(for: full.article, stored: full.content)
            }
            .toolbar {
                ToolbarItemGroup {
                    if let url = URL(string: full.article.link) {
                        ShareLink(item: url)
                        Button("Open in Browser", systemImage: "safari") { NSWorkspace.shared.open(url) }
                    }
                }
            }
        } else {
            ContentUnavailableView("Select an article", systemImage: "doc.text", description: Text("Pick something from the list to read it here."))
        }
    }
}
