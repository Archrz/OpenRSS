import AppKit
import SwiftUI

struct ReaderView: View {
    @Environment(Library.self) private var library
    @State private var loaded: (id: Int64, html: String)?
    @State private var showOriginal = false

    var body: some View {
        if let id = library.selectedArticle, let full = library.fullArticle(id) {
    @ViewBuilder
    private func actions(_ article: Article?) -> some View {
        let id = article?.id ?? 0
        let starred =
            library.articles.first { $0.id == id }?.starred
            ?? article?.starred ?? false
        let link =
            article.map { URL(string: $0.link) } ?? URL(string: "about:blank")
        Group {
            BarButton(
                icon: starred ? "star.fill" : "star",
                help: starred ? "Remove Star" : "Star"
            ) { library.setStarred(id, !starred) }
            BarButton(
                icon: showOriginal ? "doc.richtext.fill" : "doc.richtext",
                help: showOriginal
                    ? "Show Extracted Page" : "Show Original Feed Content"
            ) { showOriginal.toggle() }
            Menu {
                Button("Copy as Markdown") { library.copyMarkdown(id) }
            } label: {
                Image(systemName: "ellipsis.circle").font(.ui(13))
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(.secondary)
            .help("More")
            if let url = link {
                BarButton(icon: "link", help: "Copy Link") {
                    article?.copyLink()
                }
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up").font(.ui(13))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Share")
                BarButton(icon: "safari", help: "Open in Browser") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .disabled(article == nil)
    }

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
