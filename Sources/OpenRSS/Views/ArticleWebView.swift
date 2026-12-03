import AppKit
import SwiftUI
import WebKit

struct ArticleWebView: NSViewRepresentable {
    let article: Article
    let html: String
    @AppStorage(Prefs.readerTextSize) private var textSize = Prefs.Default
        .textSize
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }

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

    private var readingTime: String? {
        let words = html.replacingOccurrences(
            of: "<[^>]*>", with: " ", options: .regularExpression
        )
        .split { $0.isWhitespace }.count
        return words < 150 ? nil : "\(max(1, words / 230)) min read"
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
