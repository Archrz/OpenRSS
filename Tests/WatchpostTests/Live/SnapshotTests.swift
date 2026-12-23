import AppKit
import WebKit
import XCTest

@testable import Watchpost

@MainActor
final class SnapshotTests: XCTestCase {
    private func page(title: String, body: String) -> String {
        """
        <!doctype html><meta charset="utf-8">
        <style>
        :root { color-scheme: dark }
        body { background: #1c1c1e; color: #e8e8ea; font-size: 17px; font-family: -apple-system; line-height: 1.7; max-width: 680px; margin: 32px auto; padding: 0 24px 48px }
        h1 { font-size: 1.6em; line-height: 1.25; margin: 0 0 8px }
        a { color: #6cb6ff }
        img { max-width: 100%; max-height: 620px; width: auto; height: auto; object-fit: contain; border-radius: 8px }
        figure { margin: 24px 0 }
        .gallery { display: flex; flex-wrap: wrap; gap: 8px; align-items: flex-start; margin: 16px 0 }
        .gallery img { flex: 1 1 220px; min-width: 0 }
        figcaption { color: #98989d; font-size: 0.85em }
        pre { overflow-x: auto; padding: 16px; background: rgba(255,255,255,0.08); border-radius: 8px }
        </style>
        <h1>\(title.htmlEscaped)</h1>
        \(body)
        """
    }

    private func snapshot(_ html: String, to path: String) async throws {
        _ = NSApplication.shared
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 760, height: 900))
        web.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(
            contentRect: web.frame, styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.orderBack(nil)
        web.loadHTMLString(html, baseURL: URL(string: "https://example.com"))
        try await Task.sleep(for: .seconds(6))
        let height =
            (try await web.evaluateJavaScript(
                "document.documentElement.scrollHeight") as? Double) ?? 900
        web.frame.size.height = min(max(height, 400), 6000)
        try await Task.sleep(for: .milliseconds(500))
        let image = try await web.takeSnapshot(
            configuration: WKSnapshotConfiguration())
        let rep = try XCTUnwrap(
            NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
            to: URL(fileURLWithPath: path))
        window.close()
    }

    func testSnapshotArticles() async throws {
        guard let list = ProcessInfo.processInfo.environment["SNAP_PAGES"],
            let out = ProcessInfo.processInfo.environment["SNAP_DIR"]
        else { throw XCTSkip("set SNAP_PAGES and SNAP_DIR") }
        for (index, line) in try String(contentsOfFile: list, encoding: .utf8)
            .split(separator: "\n").enumerated()
        {
            let parts = line.components(separatedBy: " ||| ")
            guard parts.count == 2 else { continue }
            let body =
                await ArticleExtractor.fetch(parts[1], title: parts[0])
                ?? "<p>EXTRACTION FAILED</p>"
            try await snapshot(
                page(title: parts[0], body: ArticleTidy.forReader(body)),
                to: "\(out)/\(index).png")
            try body.write(
                toFile: "\(out)/\(index).html", atomically: true,
                encoding: .utf8)
        }
    }

    func testSnapshotStoredHTML() async throws {
        guard let file = ProcessInfo.processInfo.environment["SNAP_STORED"],
            let out = ProcessInfo.processInfo.environment["SNAP_DIR"]
        else { throw XCTSkip("set SNAP_STORED and SNAP_DIR") }
        let html = try String(contentsOfFile: file, encoding: .utf8)
        try await snapshot(
            page(title: "raw", body: html), to: "\(out)/stored-raw.png")
        try await snapshot(
            page(title: "stripped", body: ArticleTidy.forReader(html)),
            to: "\(out)/stored-stripped.png")
    }
}
