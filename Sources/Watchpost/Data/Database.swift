import Foundation
import SQLite3

struct DatabaseError: LocalizedError {
    let errorDescription: String?
}

private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class Database {
    private var handle: OpaquePointer?

    init(path: String) throws {
        let existed = FileManager.default.fileExists(atPath: path)
        guard sqlite3_open(path, &handle) == SQLITE_OK else { throw failure() }
        try prepareStorage(path: path, existed: existed)
    }

    deinit { sqlite3_close(handle) }

    static func openOrRecover(path: String) -> Database {
        if let database = try? Database(path: path) { return database }
        let files = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        if files.fileExists(atPath: path) {
            try? files.moveItem(atPath: path, toPath: "\(path).broken-\(stamp)")
        }
        for suffix in ["-wal", "-shm"] {
            try? files.removeItem(atPath: path + suffix)
        }
        if let database = try? Database(path: path) { return database }
        return try! Database(path: ":memory:")
    }

    private func prepareStorage(path: String, existed: Bool) throws {
        try execute("PRAGMA busy_timeout = 3000")
        try execute("PRAGMA foreign_keys = ON")
        let probe = try query("SELECT count(*) FROM sqlite_master") {
            $0.int(0)
        }[0]
        if existed, probe > 0, try needsMigration() { backUp(path: path) }
        try execute("PRAGMA journal_mode = WAL")
        try execute(databaseSchema)
        let indexed = try query("SELECT count(*) FROM articles_fts") {
            $0.int(0)
        }[0]
        let total = try query("SELECT count(*) FROM articles") { $0.int(0) }[0]
        try addColumn(
            "starred", to: "articles", definition: "INTEGER NOT NULL DEFAULT 0")
        try addColumn(
            "alert", to: "articles", definition: "INTEGER NOT NULL DEFAULT 0")
        try addColumn(
            "folder", to: "feeds", definition: "TEXT NOT NULL DEFAULT ''")
        try addColumn(
            "custom_title", to: "feeds", definition: "TEXT NOT NULL DEFAULT ''")
        try addColumn(
            "notify", to: "feeds", definition: "INTEGER NOT NULL DEFAULT 0")
        try addColumn(
            "full_page", to: "feeds", definition: "INTEGER NOT NULL DEFAULT 0")
        try execute(
            "UPDATE articles SET pub_date = '20' || substr(pub_date, 3) WHERE pub_date GLOB '00[0-9][0-9]-*'"
        )
        if indexed == 0 && total > 0 {
            try execute(
                "INSERT INTO articles_fts(articles_fts) VALUES('rebuild')")
        }
    }

    private static let expectedColumns = [
        ("articles", "starred"), ("articles", "alert"), ("feeds", "folder"),
        ("feeds", "custom_title"),
        ("feeds", "notify"), ("feeds", "full_page"),
    ]

    private func needsMigration() throws -> Bool {
        for (table, column) in Database.expectedColumns {
            let tables = try query(
                "SELECT count(*) FROM sqlite_master WHERE name = ?", [table]
            ) { $0.int(0) }[0]
            if tables == 0 { continue }
            if try !hasColumn(column, in: table) { return true }
        }
        return false
    }

    private func backUp(path: String) {
        guard
            let verdict = try? query(
                "PRAGMA quick_check(1)", [], { $0.text(0) }
            ).first, verdict == "ok"
        else { return }
        let files = FileManager.default
        let temp = path + ".bak.tmp"
        try? files.removeItem(atPath: temp)
        guard (try? execute("VACUUM INTO \(temp.sqlQuoted)")) != nil else {
            try? files.removeItem(atPath: temp)
            return
        }
        let target = URL(fileURLWithPath: path + ".bak")
        if files.fileExists(atPath: target.path) {
            _ = try? files.replaceItemAt(
                target, withItemAt: URL(fileURLWithPath: temp))
        } else {
            try? files.moveItem(atPath: temp, toPath: target.path)
        }
        try? files.removeItem(atPath: temp)
    }

    private func hasColumn(_ column: String, in table: String) throws -> Bool {
        try query(
            "SELECT count(*) FROM pragma_table_info(?) WHERE name = ?",
            [table, column]
        ) { $0.int(0) }[0] > 0
    }

    private func addColumn(_ name: String, to table: String, definition: String)
        throws
    {
        if try !hasColumn(name, in: table) {
            try execute("ALTER TABLE \(table) ADD COLUMN \(name) \(definition)")
        }
    }

    var changes: Int { Int(sqlite3_changes(handle)) }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
            throw failure()
        }
    }

    func run(_ sql: String, _ args: [Any?] = []) throws {
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE || code == SQLITE_ROW else { throw failure() }
    }

    func query<T>(_ sql: String, _ args: [Any?] = [], _ read: (Row) -> T) throws
        -> [T]
    {
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        var rows: [T] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            rows.append(read(Row(stmt: stmt)))
        }
        return rows
    }

    func inTransaction(_ body: () throws -> Void) throws {
        try execute("BEGIN")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String, _ args: [Any?]) throws -> OpaquePointer
    {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK,
            let stmt
        else {
            throw failure()
        }
        for (index, arg) in args.enumerated() {
            let position = Int32(index + 1)
            switch arg {
            case let value as Int:
                sqlite3_bind_int64(stmt, position, Int64(value))
            case let value as Int64: sqlite3_bind_int64(stmt, position, value)
            case let value as String:
                sqlite3_bind_text(stmt, position, value, -1, transient)
            default: sqlite3_bind_null(stmt, position)
            }
        }
        return stmt
    }

    private func failure() -> DatabaseError {
        DatabaseError(errorDescription: String(cString: sqlite3_errmsg(handle)))
    }
}
