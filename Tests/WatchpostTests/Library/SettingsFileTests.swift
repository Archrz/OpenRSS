import XCTest

@testable import Watchpost

final class SettingsFileTests: XCTestCase {
    @MainActor
    func testSettingsFileRoundTrip() throws {
        let url = URL(
            fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString
                + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let file = SettingsFile(url: url, defaults: defaults)
        var cap = 0
        file.keepPerFeed = (get: { cap }, set: { cap = $0 })

        try Data(
            #"{"theme": "dark", "text_size": 99, "muted_words": ["deal", "giveaway"], "keep_per_feed": 250, "sort_order": "oldest", "reader_font": "comic"}"#
                .utf8
        ).write(to: url)
        file.load()
        XCTAssertEqual(defaults.integer(forKey: Prefs.appearanceKey), 2)
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 26)
        XCTAssertEqual(
            defaults.string(forKey: Prefs.mutedWordsKey), "deal, giveaway")
        XCTAssertEqual(cap, 250)
        XCTAssertEqual(defaults.string(forKey: Prefs.sortOrderKey), "oldest")
        XCTAssertNil(defaults.string(forKey: Prefs.readerFontKey))
        XCTAssertTrue(file.serialized().contains(#""reader_font" : "sans""#))

        defaults.set(1, forKey: Prefs.appearanceKey)
        file.sync()
        XCTAssertTrue(
            try String(contentsOf: url, encoding: .utf8).contains(
                #""theme" : "light""#))

        try Data("{ nope".utf8).write(to: url)
        file.load()
        XCTAssertNotNil(file.error)
    }

    @MainActor
    func testQuickChangesAreNotRolledBackBySync() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        defaults.set(17, forKey: Prefs.readerTextSize)
        let file = SettingsFile(url: url, defaults: defaults)
        file.start(keepPerFeed: (get: { 0 }, set: { _ in }))

        for size in [16, 15] {
            defaults.set(size, forKey: Prefs.readerTextSize)
            file.sync()
        }
        defaults.set(14, forKey: Prefs.readerTextSize)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: url.path)
        file.sync()
        file.sync()
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 14)
        XCTAssertTrue(
            try String(contentsOf: url, encoding: .utf8).contains(
                #""text_size" : 14"#))
    }

    @MainActor
    func testEditsMadeOutsideTheAppStillApply() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        defaults.set(17, forKey: Prefs.readerTextSize)
        let file = SettingsFile(url: url, defaults: defaults)
        file.start(keepPerFeed: (get: { 0 }, set: { _ in }))

        let edited = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(
                of: #""text_size" : 17"#, with: #""text_size" : 21"#)
        try edited.write(to: url, atomically: true, encoding: .utf8)
        file.sync()
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 21)

        defaults.set(19, forKey: Prefs.readerTextSize)
        file.sync()
        file.sync()
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 19)
    }
}
