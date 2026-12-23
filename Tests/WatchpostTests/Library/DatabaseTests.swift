import XCTest

@testable import Watchpost

final class DatabaseTests: XCTestCase {
    func testStarredColumnIsAddedToAnOldDatabase() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".db"
        let old = try Database(path: path)
        try old.execute("ALTER TABLE articles DROP COLUMN starred")
        let upgraded = try Database(path: path)
        try upgraded.run(
            "INSERT INTO feeds(url, title) VALUES(?, ?)",
            ["https://b.test/feed", "B"])
        try upgraded.run(
            "INSERT INTO articles(feed_id, link, title, fetched_at, starred) VALUES(?, ?, ?, ?, 1)",
            [
                try XCTUnwrap(
                    upgraded.query("SELECT last_insert_rowid()") { $0.int(0) }
                        .first), "https://b.test/1", "Starred",
                Date().sqlText,
            ])
        let starred = try upgraded.query(
            "SELECT count(*) FROM articles WHERE starred = 1"
        ) { $0.int(0) }
        XCTAssertEqual(starred, [1])
    }

    func testYearZeroDatesFromTwoDigitYearsAreRepaired() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".db"
        let first = try Database(path: path)
        try first.run("INSERT INTO feeds(id, url, title) VALUES(1, ?, ?)", ["https://c.test/feed", "C"])
        for (link, date) in [("a", "0026-12-18T21:00:59Z"), ("b", "2026-12-18T21:00:59Z"), ("c", "")] {
            try first.run(
                "INSERT INTO articles(feed_id, link, title, pub_date, fetched_at) VALUES(1, ?, ?, ?, ?)",
                [link, link, date, Date().sqlText])
        }
        let reopened = try Database(path: path)
        let dates = try reopened.query("SELECT pub_date FROM articles ORDER BY link") { $0.text(0) }
        XCTAssertEqual(dates, ["2026-12-18T21:00:59Z", "2026-12-18T21:00:59Z", ""])
    }

    func testDatabaseRoundTripAndSearchIndex() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".db"
        let db = try Database(path: path)
        try db.run(
            "INSERT INTO feeds(url, title) VALUES(?, ?)",
            ["https://a.test/feed", "Site"])
        try db.run(
            "INSERT INTO articles(feed_id, link, title, summary, content, fetched_at) VALUES(?, ?, ?, ?, ?, ?)",
            [
                try XCTUnwrap(
                    db.query("SELECT last_insert_rowid()") { $0.int(0) }.first),
                "https://a.test/1", "Zero day found", "",
                "details about android",
                Date().sqlText,
            ]
        )
        let hits = try db.query(
            "SELECT rowid FROM articles_fts WHERE articles_fts MATCH ?",
            ["\"zero day\""]
        ) { $0.int(0) }
        XCTAssertEqual(hits.count, 1)
        try db.run("DELETE FROM feeds")
        XCTAssertEqual(
            try db.query("SELECT count(*) FROM articles") { $0.int(0) }, [0])
    }
}

final class DatabaseSafetyTests: XCTestCase {
    private func legacyDatabase(at path: String) throws {
        let db = try Database(path: path)
        try db.execute("ALTER TABLE feeds DROP COLUMN custom_title")
        try db.run(
            "INSERT INTO feeds(url, title) VALUES('https://a.com/f', 'A')")
    }

    func testBackupMadeBeforeMigrationOnly() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        try legacyDatabase(at: path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + ".bak"))
        _ = try Database(path: path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path + ".bak"))
        let backup = try Database(path: path + ".bak")
        XCTAssertEqual(
            try backup.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 1)
    }

    func testNoMigrationNoBackupAndNoFreshBackup() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        _ = try Database(path: path)
        _ = try Database(path: path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + ".bak"))
    }

    func testBackupKeepsOnlyLatest() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        try legacyDatabase(at: path)
        _ = try Database(path: path)
        try legacyDatabase2(path)
        _ = try Database(path: path)
        let backup = try Database(path: path + ".bak")
        XCTAssertEqual(
            try backup.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 2)
    }

    private func legacyDatabase2(_ path: String) throws {
        let db = try Database(path: path)
        try db.run(
            "INSERT INTO feeds(url, title) VALUES('https://b.com/f', 'B')")
        try db.execute("ALTER TABLE feeds DROP COLUMN custom_title")
    }

    func testBrokenFileIsMovedAsideAndFreshStarts() throws {
        let dir = try tempDir()
        let path = dir.appendingPathComponent("o.db").path
        try Data("this is not a database at all".utf8).write(
            to: URL(fileURLWithPath: path))
        let db = Database.openOrRecover(path: path)
        XCTAssertEqual(
            try db.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 0)
        let names = try FileManager.default.contentsOfDirectory(
            atPath: dir.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("o.db.broken-") })
    }

    func testWALAndBusyTimeout() throws {
        let db = try Database(
            path: try tempDir().appendingPathComponent("o.db").path)
        XCTAssertEqual(
            try db.query("PRAGMA journal_mode") { $0.text(0) }[0], "wal")
        XCTAssertEqual(
            try db.query("PRAGMA busy_timeout") { $0.int(0) }[0], 3000)
    }
}
