import Foundation
import SQLite3

let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

let dbPath =
    ProcessInfo.processInfo.environment["WATCHPOST_DB"]
    ?? NSHomeDirectory()
    + "/Library/Application Support/Watchpost/watchpost.db"

var db: OpaquePointer?

func query(_ sql: String, _ args: [Any], _ row: (OpaquePointer) -> Void)
    -> String?
{
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
        return String(cString: sqlite3_errmsg(db))
    }
    defer { sqlite3_finalize(stmt) }
    for (index, arg) in args.enumerated() {
        let slot = Int32(index + 1)
        if let value = arg as? Int {
            sqlite3_bind_int64(stmt, slot, Int64(value))
        } else if let value = arg as? String {
            sqlite3_bind_text(stmt, slot, value, -1, transient)
        }
    }
    while sqlite3_step(stmt) == SQLITE_ROW { row(stmt!) }
    return nil
}

func text(_ stmt: OpaquePointer, _ column: Int32) -> String {
    sqlite3_column_text(stmt, column).map { String(cString: $0) } ?? ""
}
