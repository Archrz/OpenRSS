import AppKit
import WebKit

@MainActor
enum BrowserFetcher {
    static func fetch(_ url: URL, patience: Int = 15) async -> Data? {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        PageCleaner.install(in: configuration.userContentController)
        let web = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 1200, height: 900),
            configuration: configuration)
        let window = NSWindow(
            contentRect: web.frame, styleMask: [], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer {
            web.stopLoading()
            window.close()
        }

        web.load(URLRequest(url: url))
        for _ in 0..<patience {
            do { try await Task.sleep(for: .seconds(1)) } catch { return nil }
            let state =
                try? await web.evaluateJavaScript(
                    "[document.title, document.body ? document.body.innerText.length : 0]"
                ) as? [Any]
            let title = (state?.first as? String)?.lowercased() ?? ""
            let length = state?.last as? Int ?? 0
            if !title.contains("just a moment"), length > 800 {
                let html =
                    try? await web.evaluateJavaScript(
                        "document.documentElement.outerHTML") as? String
                return html.map { Data($0.utf8) }
            }
        }
        return nil
    }
}
