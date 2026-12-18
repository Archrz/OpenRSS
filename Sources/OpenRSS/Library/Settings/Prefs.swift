import Foundation

enum Prefs {
    static let refreshMinutes = "refreshMinutes"
    static let readerTextSize = "readerTextSize"
    static let markReadOnOpenKey = "markReadOnOpen"
    static let browserFallbackKey = "browserFallback"

    static let compactListKey = "compactList"
    static let showSummariesKey = "showSummaries"
    static let savedSearchesKey = "savedSearches"
    static let appearanceKey = "appearance"
    static let mutedWordsKey = "mutedWords"
    static let sortOrderKey = "sortOrder"
    static let readerFontKey = "readerFont"
    static let readerWidth = "articleWidth"
    static let sortOrders = ["newest", "oldest"]
    static let readerFonts = ["sans", "serif", "mono"]

    enum Default {
        static let appearance = 0
        static let compactList = false
        static let showSummaries = true
        static let mutedWords = ""
        static let sortOrder = "newest"
        static let readerFont = "sans"
        static let refreshMinutes = 30
        static let textSize = 17
        static let readerWidth = 0
        static let markReadOnOpen = true
        static let browserFallback = true
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            appearanceKey: Default.appearance,
            compactListKey: Default.compactList,
            showSummariesKey: Default.showSummaries,
            mutedWordsKey: Default.mutedWords,
            sortOrderKey: Default.sortOrder,
            readerFontKey: Default.readerFont,
            refreshMinutes: Default.refreshMinutes,
            readerTextSize: Default.textSize,
            readerWidth: Default.readerWidth,
            markReadOnOpenKey: Default.markReadOnOpen,
            browserFallbackKey: Default.browserFallback,
        ])
    }

    static var mutedWords: [String] {
        (UserDefaults.standard.string(forKey: mutedWordsKey) ?? "")
            .split { $0 == "," || $0 == "\n" }
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
    }

    static var markReadOnOpen: Bool {
        UserDefaults.standard.object(forKey: markReadOnOpenKey) as? Bool
            ?? Default.markReadOnOpen
    }
    static var browserFallback: Bool {
        UserDefaults.standard.object(forKey: browserFallbackKey) as? Bool
            ?? Default.browserFallback
    }
}
