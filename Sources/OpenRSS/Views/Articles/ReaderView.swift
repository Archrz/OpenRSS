import AppKit
import SwiftUI

struct ReaderView: View {
    @Environment(Library.self) private var library
    @State private var loaded: (id: Int64, html: String)?
    @State private var showOriginal = false
    @State private var copiedLink = false

    var body: some View {
        VStack(spacing: 0) {
            actionBar
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var actionBar: some View {
        HStack(spacing: Style.space4) {
            Spacer()
            actions(
                library.selectedArticle.flatMap(library.fullArticle)?.article)
        }
        .padding(.horizontal, Style.space16)
        .frame(height: Style.titlebar)
    }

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
                BarButton(
                    icon: copiedLink ? "checkmark" : "link",
                    help: copiedLink ? "Copied" : "Copy Link"
                ) {
                    article?.copyLink()
                    withAnimation { copiedLink = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation { copiedLink = false }
                    }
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

    @ViewBuilder
    private var content: some View {
        if let id = library.selectedArticle, let full = library.fullArticle(id)
        {
            Group {
                if let loaded, loaded.id == id {
                    ArticleWebView(
                        article: full.article,
                        html: showOriginal
                            ? (full.content.isEmpty
                                ? full.article.summary : full.content)
                            : loaded.html)
                } else {
                    ProgressView("Loading article…")
                }
            }
            .id(id)
            .onChange(of: id) { showOriginal = false }
            .task(id: id) {
                let html = await library.readableContent(
                    for: full.article, stored: full.content)
                if !Task.isCancelled { loaded = (id, html) }
            }
        } else {
            ContentUnavailableView(
                "Select an article", systemImage: "doc.text",
                description: Text(
                    "Pick something from the list to read it here."))
        }
    }
}
