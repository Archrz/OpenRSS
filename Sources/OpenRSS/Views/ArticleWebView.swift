import AppKit
import SwiftUI
import WebKit

struct ArticleWebView: NSViewRepresentable {
    let article: Article
    let authorLine: String
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        PageCleaner.install(in: configuration.userContentController)
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.appearance = NSAppearance(named: .darkAqua)
        web.underPageBackgroundColor = NSColor(white: 0.11, alpha: 1)
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        guard context.coordinator.loaded != article.id else { return }
        context.coordinator.loaded = article.id
        web.loadHTMLString(page, baseURL: URL(string: article.link))
    }

    private var page: String {
        let byline = [article.feedTitle, authorLine, article.pubDate?.formatted(date: .long, time: .omitted)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        let body = html.isEmpty ? "<p class=\"meta\">No preview available. Use Open in Browser to read this one.</p>" : html
        return """
        <!doctype html><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: http: data:; style-src 'unsafe-inline'">
        <style>
        :root { color-scheme: dark }
        body { background: #1c1c1e; color: #e8e8ea; font: -apple-system-body; line-height: 1.7; max-width: 680px; margin: 32px auto; padding: 0 24px 48px }
        h1 { font-size: 1.6em; line-height: 1.25; margin: 0 0 8px }
        .meta { color: #98989d; font-size: 0.85em; margin: 0 0 32px }
        a { color: #6cb6ff }
        img { max-width: 100%; height: auto; border-radius: 8px }
        figure { margin: 24px 0 }
        figcaption { color: #98989d; font-size: 0.85em }
        pre { overflow-x: auto; padding: 16px; background: rgba(255,255,255,0.08); border-radius: 8px }
        table { border-collapse: collapse }
        td, th { border: 1px solid rgba(255,255,255,0.15); padding: 8px }
        </style>
        <h1>\(escape(article.title))</h1>
        <p class="meta">\(escape(byline.joined(separator: " · ")))</p>
        \(body)
        """
    }

    private func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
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
