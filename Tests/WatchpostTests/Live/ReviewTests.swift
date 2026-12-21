import AppKit
import WebKit
import XCTest

@testable import Watchpost

@MainActor
final class ReviewTests: XCTestCase {
    func testReviewLatest() async throws {
        guard let file = ProcessInfo.processInfo.environment["REVIEW_JSON"],
            let out = ProcessInfo.processInfo.environment["REVIEW_DIR"]
        else { throw XCTSkip("set REVIEW_JSON and REVIEW_DIR") }
        let items =
            try JSONSerialization.jsonObject(
                with: Data(contentsOf: URL(fileURLWithPath: file)))
            as? [[String: Any]] ?? []
        _ = NSApplication.shared
        for (index, item) in items.enumerated() {
            let title = item["title"] as? String ?? ""
            let link = item["link"] as? String ?? ""
            let stored = item["content"] as? String ?? ""
            let fullPage = item["fullPage"] as? Bool ?? false
            let version = item["full"] as? Int ?? 0
            let refresh =
                version < ArticleExtractor.version && (fullPage || version > 0)
            var source = "stored"
            var body = stored
            if stored.count < 1500 || refresh {
                if let extracted = await ArticleExtractor.fetch(
                    link, title: title),
                    refresh || extracted.count > stored.count
                {
                    body = extracted
                    source = "extracted"
                } else {
                    source = "stored-short"
                }
            }
            body = ArticleTidy.forReader(body)
            let html = """
                <!doctype html><meta charset="utf-8">
                <style>
                :root { color-scheme: dark }
                body { background: #1c1c1e; color: #e8e8ea; font-size: 17px; font-family: -apple-system; line-height: 1.7; margin: 32px auto; padding: 0 24px 48px }
                h1 { font-size: 1.6em; line-height: 1.25; margin: 0 0 8px }
                .meta { color: #98989d; font-size: 0.85em; margin: 0 0 32px }
                a { color: #6cb6ff }
                img { max-width: 100%; max-height: 620px; width: auto; height: auto; object-fit: contain; border-radius: 8px }
                figure { margin: 24px 0 }
                .gallery { display: flex; flex-wrap: wrap; gap: 8px; align-items: flex-start; margin: 16px 0 }
                .gallery img { flex: 1 1 220px; min-width: 0 }
                figcaption { color: #98989d; font-size: 0.85em }
                pre { overflow-x: auto; padding: 16px; background: rgba(255,255,255,0.08); border-radius: 8px }
                table { border-collapse: collapse }
                </style>
                <h1>\(title.htmlEscaped)</h1>
                <p class="meta">\((item["feed"] as? String ?? "").htmlEscaped)</p>
                \(body)
                """
            let name = String(format: "%02d", index)
            try body.write(
                toFile: "\(out)/\(name).html", atomically: true,
                encoding: .utf8)
            try "\(source)\t\(item["feed"] as? String ?? "")\t\(title)\t\(link)"
                .write(
                    toFile: "\(out)/\(name).txt", atomically: true,
                    encoding: .utf8)
            let web = WKWebView(
                frame: NSRect(x: 0, y: 0, width: 760, height: 900))
            web.appearance = NSAppearance(named: .darkAqua)
            let window = NSWindow(
                contentRect: web.frame, styleMask: [.titled],
                backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = web
            window.orderBack(nil)
            web.loadHTMLString(html, baseURL: URL(string: link))
            try await Task.sleep(for: .seconds(4))
            let height =
                (try await web.evaluateJavaScript(
                    "document.documentElement.scrollHeight") as? Double) ?? 900
            web.frame.size.height = min(max(height, 400), 7000)
            try await Task.sleep(for: .milliseconds(300))
            let image = try await web.takeSnapshot(
                configuration: WKSnapshotConfiguration())
            let rep = try XCTUnwrap(
                NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
            window.close()
        }
    }
}
