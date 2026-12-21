import AppKit
import Foundation

@MainActor @Observable
final class SettingsFile {
    var error: String?
    var keepPerFeed: (get: () -> Int, set: (Int) -> Void)?
    var savedSearches: (get: () -> [String], set: ([String]) -> Void)?

    let url: URL
    private let defaults: UserDefaults
    private var seenText: String?
    private var lastState = ""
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
            .appendingPathComponent("Watchpost")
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

    func sync() {
        if let text = try? String(contentsOf: url, encoding: .utf8),
            text != seenText
        {
            load()
            return
        }
        guard error == nil else { return }
        let state = serialized()
        guard state != lastState else { return }
        try? state.write(to: url, atomically: true, encoding: .utf8)
        seenText = state
        lastState = state
    }

    func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        seenText = String(decoding: data, as: UTF8.self)
        guard
            let object = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any]
        else {
            error = "settings.json isn't valid JSON, so the app is ignoring it."
            return
        }
        error = nil
        apply(object)
        lastState = serialized()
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
        if let words = json["alert_words"] as? [String] {
            set(Prefs.alertWordsKey, words.joined(separator: ", "))
        }
        if let value = json["keep_per_feed"] as? Int, let keepPerFeed,
            keepPerFeed.get() != max(0, value)
        {
            keepPerFeed.set(max(0, value))
        }
    }

    func serialized() -> String {
        func words(_ key: String) -> [String] {
            (defaults.string(forKey: key) ?? "")
                .split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }.filter { !$0.isEmpty }
        }
        var values: [String: Any] = [
            "theme": Self.themes[
                min(max(defaults.integer(forKey: Prefs.appearanceKey), 0), 2)],
            "text_size": defaults.integer(forKey: Prefs.readerTextSize),
            "article_width": defaults.integer(forKey: Prefs.readerWidth),
            "refresh_minutes": defaults.integer(forKey: Prefs.refreshMinutes),
            "muted_words": words(Prefs.mutedWordsKey),
            "alert_words": words(Prefs.alertWordsKey),
            "keep_per_feed": keepPerFeed?.get() ?? 0,
            "saved_searches": savedSearches?.get() ?? [],
        ]
        for (name, key) in Self.boolKeys {
            values[name] = defaults.bool(forKey: key)
        }
        for (name, key, allowed, fallback) in Self.choiceKeys {
            values[name] =
                defaults.string(forKey: key).flatMap {
                    allowed.contains($0) ? $0 : nil
                } ?? fallback
        }
        let data = try? JSONSerialization.data(
            withJSONObject: values,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return (data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}")
            + "\n"
    }

    private func set(_ key: String, _ value: AnyHashable) {
        if defaults.object(forKey: key) as? AnyHashable == value { return }
        defaults.set(value, forKey: key)
    }
}
