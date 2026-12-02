import Foundation
import SQLite3

struct DatabaseError: LocalizedError {
    let errorDescription: String?
}

private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class Database {
    private var handle: OpaquePointer?

    init(path: String) throws {
        guard sqlite3_open(path, &handle) == SQLITE_OK else { throw failure() }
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
            "folder", to: "feeds", definition: "TEXT NOT NULL DEFAULT ''")
        try addColumn(
            "custom_title", to: "feeds", definition: "TEXT NOT NULL DEFAULT ''")
        try addColumn(
            "notify", to: "feeds", definition: "INTEGER NOT NULL DEFAULT 0")
        try addColumn(
            "full_page", to: "feeds", definition: "INTEGER NOT NULL DEFAULT 0")
        if indexed == 0 && total > 0 {
            try execute(
                "INSERT INTO articles_fts(articles_fts) VALUES('rebuild')")
        }
    }

    var lastInsertID: Int64 { sqlite3_last_insert_rowid(handle) }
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
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }

    func run(_ sql: String, _ args: [Any?] = []) throws {
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE || code == SQLITE_ROW else { throw failure() }
    }

    func query<T>(_ sql: String, _ args: [Any?] = [], _ read: (Row) -> T) throws -> [T] {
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

    private func prepare(_ sql: String, _ args: [Any?]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw failure() }
        for (index, arg) in args.enumerated() {
            let position = Int32(index + 1)
            switch arg {
            case let value as Int: sqlite3_bind_int64(stmt, position, Int64(value))
            case let value as Int64: sqlite3_bind_int64(stmt, position, value)
            case let value as String: sqlite3_bind_text(stmt, position, value, -1, transient)
            default: sqlite3_bind_null(stmt, position)
            }
        }
        return stmt
    }

    private func failure() -> DatabaseError {
        DatabaseError(errorDescription: String(cString: sqlite3_errmsg(handle)))
    }
}
