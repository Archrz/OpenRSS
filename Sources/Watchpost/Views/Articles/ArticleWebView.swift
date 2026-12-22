import AppKit
import SwiftUI
import WebKit

struct ArticleWebView: NSViewRepresentable {
    let article: Article
    let html: String
    @AppStorage(Prefs.readerTextSize) private var textSize = Prefs.Default
        .textSize
    @AppStorage(Prefs.readerFontKey) private var readerFont = Prefs.Default
        .readerFont
    @AppStorage(Prefs.readerWidth) private var readerWidth = Prefs.Default
        .readerWidth
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        PageCleaner.install(in: configuration.userContentController)
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        web.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        web.underPageBackgroundColor =
            Style.surfaceColor
        let key =
            "\(article.id)-\(textSize)-\(readerWidth)-\(dark)-\(readerFont)-\(html.count)"
        guard context.coordinator.loaded != key else { return }
        context.coordinator.loaded = key
        web.loadHTMLString(page, baseURL: URL(string: article.link))
    }

    private var readingTime: String? {
        let words = html.plainText.split { $0.isWhitespace }.count
        return words < 150 ? nil : "\(max(1, words / 230)) min read"
    }

    private var fontFamily: String {
        switch readerFont {
        case "serif": "ui-serif, 'New York', Georgia, serif"
        case "mono": "ui-monospace, Menlo, monospace"
        default: "-apple-system"
        }
    }

    private var page: String {
        let byline = [
            article.feedTitle, article.author,
            article.pubDate?.formatted(date: .long, time: .omitted),
            readingTime,
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        let body =
            html.isEmpty
            ? "<p class=\"meta\">No preview available. Use Open in Browser to read this one.</p>"
            : ArticleTidy.forReader(html)
        let wash = dark ? "rgba(255,255,255,0.08)" : "rgba(0,0,0,0.05)"
        let line = dark ? "rgba(255,255,255,0.15)" : "rgba(0,0,0,0.15)"
        let secondary = dark ? "#98989d" : "#6e6e73"
        return """
            <!doctype html><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: http: data:; media-src https: http:; style-src 'unsafe-inline'">
            <style>
            :root { color-scheme: \(dark ? "dark" : "light") }
            body { background: \(Style.css(dark ? Style.surfaceDark : Style.surfaceLight)); color: \(dark ? "#e8e8ea" : "#1d1d1f"); font-size: \(textSize)px; font-family: \(fontFamily); line-height: 1.7; max-width: \(readerWidth > 0 ? "\(readerWidth)px" : "none"); margin: 32px auto; padding: 0 24px 48px; overflow-wrap: break-word }
            p, li, blockquote, h1, h2, h3, h4, h5, h6, figcaption, td, th { unicode-bidi: plaintext; text-align: start }
            h1.title { font-size: 1.6em; line-height: 1.25; margin: 0 0 8px }
            .meta { color: \(secondary); font-size: 0.85em; margin: 0 0 32px }
            a { color: \(dark ? "#6cb6ff" : "#0066cc") }
            img { max-width: 100%; max-height: 70vh; width: auto; height: auto; object-fit: contain; border-radius: 8px }
            audio { width: 100%; margin: 16px 0 }
            figure { margin: 24px 0 }
            .gallery { display: flex; flex-wrap: wrap; gap: 8px; align-items: flex-start; margin: 16px 0 }
            .gallery img, .gallery figure { flex: 1 1 220px; min-width: 0 }
            .gallery figure { margin: 0 }
            figcaption { display: block; color: \(secondary); font-size: 0.85em; margin-top: 6px }
            code, pre { font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 0.88em }
            :not(pre) > code { padding: 0.15em 0.4em; border-radius: 5px; background: \(wash); overflow-wrap: anywhere }
            pre { overflow-x: auto; padding: 16px; margin: 24px 0; background: \(wash); border: 1px solid \(line); border-radius: 8px; line-height: 1.5; tab-size: 4; white-space: pre }
            pre code { padding: 0; background: none; font-size: 1em }
            blockquote { margin: 24px 0; padding: 0; padding-inline-start: 16px; border-inline-start: 3px solid \(line); color: \(secondary) }
            h1, h2, h3, h4, h5, h6 { line-height: 1.3; margin: 1.8em 0 0.5em }
            h1 { font-size: 1.5em } h2 { font-size: 1.35em } h3 { font-size: 1.15em } h4, h5, h6 { font-size: 1em }
            hr { border: 0; border-top: 1px solid \(line); margin: 32px 0 }
            ul, ol { padding-inline-start: 1.5em } li { margin: 0.3em 0 }
            .carousel { display: flex; gap: 12px; overflow-x: auto; scroll-snap-type: x mandatory; margin: 24px 0 }
            .carousel > .slide { flex: 0 0 92%; scroll-snap-align: center; min-width: 0 }
            .slide figure { margin: 0 } .slide img { display: block; margin: 0 auto }
            table { display: block; max-width: 100%; overflow-x: auto; border-collapse: collapse; margin: 24px 0 }
            td, th { border: 1px solid \(line); padding: 8px; vertical-align: top }
            th { background: \(wash) }
            </style>
            <h1 class="title">\(article.title.htmlEscaped)</h1>
            <p class="meta">\(byline.joined(separator: " · ").htmlEscaped)</p>
            \(body)
            """
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loaded: String?

        func webView(
            _ webView: WKWebView,
            decidePolicyFor action: WKNavigationAction,
            preferences: WKWebpagePreferences,
            decisionHandler:
                @escaping (WKNavigationActionPolicy, WKWebpagePreferences) ->
                Void
        ) {
            if action.navigationType == .linkActivated,
                let url = action.request.url
            {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel, preferences)
                return
            }
            preferences.allowsContentJavaScript = false
            decisionHandler(.allow, preferences)
        }
    }
}
