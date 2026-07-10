import Foundation
import SQLite3

/// A private, on-device full-text index that is populated only after the user
/// grants folder access. It stores paths and Markdown text, never telemetry.
actor FolderSearchIndex {
    private var database: OpaquePointer?
    private let databaseURL: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MDView", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        databaseURL = support.appendingPathComponent("FolderIndex.sqlite")
        if sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK {
            sqlite3_exec(database, "PRAGMA journal_mode=WAL;", nil, nil, nil)
            sqlite3_exec(database, "PRAGMA synchronous=NORMAL;", nil, nil, nil)
            sqlite3_exec(database, "CREATE VIRTUAL TABLE IF NOT EXISTS documents USING fts5(path UNINDEXED, name, content, tokenize='unicode61 remove_diacritics 2');", nil, nil, nil)
        }
    }

    func rebuild(with files: [URL]) {
        guard database != nil else { return }
        execute("BEGIN IMMEDIATE;")
        execute("DELETE FROM documents;")
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "INSERT INTO documents(path,name,content) VALUES(?,?,?);", -1, &statement, nil) == SQLITE_OK else {
            execute("ROLLBACK;"); return
        }
        defer { sqlite3_finalize(statement); execute("COMMIT;") }
        for file in files {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
                  (attributes[.size] as? NSNumber)?.intValue ?? 0 <= 5 * 1_024 * 1_024,
                  let content = try? String(contentsOf: file, encoding: .utf8) else { continue }
            sqlite3_bind_text(statement, 1, file.path, -1, sqliteTransient)
            sqlite3_bind_text(statement, 2, file.lastPathComponent, -1, sqliteTransient)
            sqlite3_bind_text(statement, 3, content, -1, sqliteTransient)
            _ = sqlite3_step(statement)
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
    }

    func search(_ query: String) -> [URL] {
        guard database != nil else { return [] }
        let terms = query.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard !terms.isEmpty else { return [] }
        let expression = terms.map { "\($0)*" }.joined(separator: " AND ")
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT path FROM documents WHERE documents MATCH ? ORDER BY rank LIMIT 250;", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, expression, -1, sqliteTransient)
        var results: [URL] = []
        while sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) {
            results.append(URL(fileURLWithPath: String(cString: value)))
        }
        return results
    }

    func removeAllData() {
        execute("DELETE FROM documents;")
        execute("VACUUM;")
    }

    private func execute(_ sql: String) { sqlite3_exec(database, sql, nil, nil, nil) }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
