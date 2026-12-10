import AppKit
import Foundation

@MainActor @Observable
final class SettingsFile {
    var keepPerFeed: (get: () -> Int, set: (Int) -> Void)?
    var savedSearches: (get: () -> [String], set: ([String]) -> Void)?

    let url: URL
    private let defaults: UserDefaults
    private var timer: Timer?

    static let themes = ["system", "light", "dark"]
    private static let boolKeys = [
        ("compact_list", Prefs.compactListKey),
        ("show_summaries", Prefs.showSummariesKey),
        ("mark_read_on_open", Prefs.markReadOnOpenKey),
        ("hidden_browser", Prefs.browserFallbackKey),
    ]
    private static let choiceKeys = [
        (
            "sort_order", Prefs.sortOrderKey, Prefs.sortOrders,
            Prefs.Default.sortOrder
        ),
        (
            "reader_font", Prefs.readerFontKey, Prefs.readerFonts,
            Prefs.Default.readerFont
        ),
    ]

    init(url: URL? = nil, defaults: UserDefaults = .standard) {
        let folder = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpenRSS")
        try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true)
        self.url = url ?? folder.appendingPathComponent("settings.json")
        self.defaults = defaults
    }

    func start(keepPerFeed: (get: () -> Int, set: (Int) -> Void)) {
        self.keepPerFeed = keepPerFeed
        if FileManager.default.fileExists(atPath: url.path) { load() }
        lastState = ""
        sync()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
    }

    func open() {
        sync()
        NSWorkspace.shared.open(url)
    }

    func apply(_ json: [String: Any]) {
        if let name = json["theme"] as? String,
            let index = Self.themes.firstIndex(of: name)
        {
            set(Prefs.appearanceKey, index)
        }
        for (name, key) in Self.boolKeys {
            if let value = json[name] as? Bool { set(key, value) }
        }
        if let value = json["text_size"] as? Int {
            set(Prefs.readerTextSize, min(26, max(13, value)))
        }
        if let value = json["article_width"] as? Int {
            set(Prefs.readerWidth, value <= 0 ? 0 : min(1600, max(400, value)))
        }
        if let value = json["refresh_minutes"] as? Int {
            set(Prefs.refreshMinutes, max(0, value))
        }
        for (name, key, allowed, _) in Self.choiceKeys {
            if let value = json[name] as? String, allowed.contains(value) {
                set(key, value)
            }
        }
        if let searches = json["saved_searches"] as? [String] {
            savedSearches?.set(searches)
        }
        if let words = json["muted_words"] as? [String] {
            set(Prefs.mutedWordsKey, words.joined(separator: ", "))
        }
        if let value = json["keep_per_feed"] as? Int, let keepPerFeed,
            keepPerFeed.get() != max(0, value)
        {
            keepPerFeed.set(max(0, value))
        }
    }

}
