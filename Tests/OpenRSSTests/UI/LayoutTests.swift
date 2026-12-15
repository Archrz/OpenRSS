import SwiftUI
import XCTest

@testable import OpenRSS

@MainActor
final class LayoutTests: XCTestCase {
    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }

    func testColumnsFillTheWindowHeight() throws {
        _ = NSApplication.shared
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true)
        let library = Library(databaseURL: dir.appendingPathComponent("a.db")) {
            _ in FetchResult(title: "T", articles: [])
        }
        let settings = SettingsFile(
            url: dir.appendingPathComponent("s.json"),
            defaults: UserDefaults(suiteName: UUID().uuidString)!)

        let host = NSHostingView(
            rootView: ContentView().environment(library).environment(settings)
                .frame(width: 1200, height: 900))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 900),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 1200, height: 900)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()

        let tallest =
            descendants(of: host).filter { $0 is NSScrollView }
            .map(\.frame.height).max() ?? 0
        XCTAssertGreaterThan(tallest, host.bounds.height - 160)
        window.close()
    }

    }
}
