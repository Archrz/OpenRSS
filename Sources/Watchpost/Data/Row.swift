import Foundation
import SQLite3

private let dateFormat = ISO8601DateFormatter()

extension Date {
    var sqlText: String { dateFormat.string(from: self) }
}

struct Row {
    let stmt: OpaquePointer

    func int(_ column: Int32) -> Int64 {
        sqlite3_column_int64(stmt, column)
    }

    func double(_ column: Int32) -> Double {
        sqlite3_column_double(stmt, column)
    }

    func text(_ column: Int32) -> String {
        sqlite3_column_text(stmt, column).map { String(cString: $0) } ?? ""
    }

    func date(_ column: Int32) -> Date? {
        dateFormat.date(from: text(column))
    }
}
