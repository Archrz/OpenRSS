import AppKit
import SwiftUI

struct ReaderView: View {
    @Environment(Library.self) private var library
    @State private var loaded: (id: Int64, html: String)?
    @State private var showOriginal = false
    @State private var copiedLink = false
    @State private var translated: (id: Int64, title: String, html: String)?
    @State private var translateTrigger = 0
    @State private var translating = false
    @State private var translateID: Int64?
    @State private var needsTranslation = false

    var body: some View {
        VStack(spacing: 0) {
            actionBar
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .translating(
            trigger: translateTrigger, texts: translating ? translationTexts : []
        ) {
            result in
            guard let id = translateID, id == library.selectedArticle else {
                return
            }
            translating = false
            translateID = nil
            guard let result, let shown = shownHTML else { return }
            translated = (
                id, result[0],
                ArticleTranslate.apply(Array(result.dropFirst()), to: shown)
            )
        }
    }

    private var shownHTML: String? {
        guard let id = library.selectedArticle, let loaded, loaded.id == id,
            let full = library.fullArticle(id)
        else { return nil }
        return showOriginal
            ? (full.content.isEmpty ? full.article.summary : full.content)
            : loaded.html
    }

    private var translationTexts: [String] {
        guard let id = library.selectedArticle,
            let title = library.fullArticle(id)?.article.title,
            let shown = shownHTML
        else { return [] }
        return [title] + ArticleTranslate.blocks(in: shown)
    }

    private func isForeign(title: String, html: String) -> Bool {
        guard #available(macOS 15, *) else { return false }
        return !ArticleTranslate.isLikelyEnglish(title + " " + html.plainText)
    }

    private func toggleTranslation() {
        if translated != nil {
            translated = nil
        } else {
            translating = true
            translateID = library.selectedArticle
            translateTrigger += 1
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
            if needsTranslation || translated != nil {
                if translating {
                    ProgressView().controlSize(.small)
                        .frame(width: 28, height: 28)
                } else {
                    BarButton(
                        icon: translated == nil ? "translate" : "globe",
                        help: translated == nil
                            ? "Translate to English" : "Show Original Language"
                    ) { toggleTranslation() }
                }
            }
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

    private func translatedArticle(_ article: Article) -> Article {
        guard let translated, translated.id == article.id else { return article }
        var copy = article
        copy.title = translated.title
        return copy
    }

    @ViewBuilder
    private var content: some View {
        if let id = library.selectedArticle, let full = library.fullArticle(id)
        {
            Group {
                if let loaded, loaded.id == id {
                    ArticleWebView(
                        article: translatedArticle(full.article),
                        html: translated?.id == id
                            ? translated?.html ?? ""
                            : showOriginal
                                ? (full.content.isEmpty
                                    ? full.article.summary : full.content)
                                : loaded.html)
                } else {
                    ProgressView("Loading article…")
                }
            }
            .id(id)
            .onChange(of: id) {
                showOriginal = false
                translated = nil
                translating = false
                translateID = nil
                needsTranslation = false
            }
            .onChange(of: showOriginal) {
                translated = nil
                translating = false
                translateID = nil
            }
            .task(id: id) {
                let html = await library.readableContent(
                    for: full.article, stored: full.content)
                if !Task.isCancelled {
                    loaded = (id, html)
                    needsTranslation = isForeign(
                        title: full.article.title, html: html)
                }
            }
        } else {
            ContentUnavailableView(
                "Select an article", systemImage: "doc.text",
                description: Text(
                    "Pick something from the list to read it here."))
        }
    }
}
