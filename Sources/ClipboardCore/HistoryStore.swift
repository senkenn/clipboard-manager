import Foundation

public final class HistoryStore {
    public static let fileName = "history.sqlite"
    /// Letters that no Command shortcut in the panel uses.
    public static let pinLetters: [Character] = Array("bdfghijklmnorstu")

    private let database: Database
    private let limit: Int
    public private(set) var items: [HistoryItem] = []

    public init(directory: URL, limit: Int = 1000) throws {
        self.limit = limit
        var directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)

        let file = directory.appendingPathComponent(Self.fileName)
        database = try Database(url: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try database.run("PRAGMA journal_mode = DELETE")
        try database.run("PRAGMA secure_delete = ON")
        try database.run("""
            CREATE TABLE IF NOT EXISTS items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                digest BLOB NOT NULL UNIQUE,
                copied_at REAL NOT NULL,
                first_copied_at REAL NOT NULL,
                copies INTEGER NOT NULL DEFAULT 1,
                application TEXT,
                text TEXT, rtf BLOB, html BLOB,
                png BLOB, width INTEGER, height INTEGER,
                pin TEXT UNIQUE, pinned_at REAL
            )
            """)
        try load()
        try database.transaction { try trim() }
        try load()
    }

    /// Pinned items come first in the order they were pinned, then the rest from newest to oldest.
    private func load() throws {
        items = try database.run("""
            SELECT id, text, width, height, copied_at, first_copied_at, copies, application, pin FROM items
            ORDER BY pin IS NULL, pinned_at, copied_at DESC, id DESC
            """).compactMap { row in
            let kind: HistoryItem.Kind
            if let text = row[1].string {
                kind = .text(text)
            } else if let width = row[2].int, let height = row[3].int {
                kind = .image(width: Int(width), height: Int(height))
            } else {
                return nil
            }
            guard let id = row[0].int, let copiedAt = row[4].double, let firstCopiedAt = row[5].double,
                  let copies = row[6].int else { return nil }
            return HistoryItem(id: id, kind: kind,
                               copiedAt: Date(timeIntervalSinceReferenceDate: copiedAt),
                               firstCopiedAt: Date(timeIntervalSinceReferenceDate: firstCopiedAt),
                               copies: Int(copies), application: row[7].string, pin: row[8].string?.first)
        }
    }

    public func add(_ content: ClipContent, from application: String? = nil, at date: Date = Date()) throws {
        guard let digest = content.digest() else { return }
        var text = Database.Value.null, rtf = text, html = text, png = text, width = text, height = text
        switch content {
        case .text(let string, let rtfData, let htmlData):
            text = .text(string)
            rtf = rtfData.map { .blob($0) } ?? .null
            html = htmlData.map { .blob($0) } ?? .null
        case .image(let data):
            guard let image = ImageCoding.decode(data) else { return }
            png = .blob(data)
            width = .integer(Int64(image.width))
            height = .integer(Int64(image.height))
        }
        try database.transaction {
            try database.run("""
                INSERT INTO items
                    (digest, copied_at, first_copied_at, application, text, rtf, html, png, width, height)
                VALUES (?1, ?2, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
                ON CONFLICT (digest) DO UPDATE SET
                    copied_at = excluded.copied_at, copies = copies + 1,
                    rtf = excluded.rtf, html = excluded.html
                """, [.blob(digest), .real(date.timeIntervalSinceReferenceDate),
                      application.map { .text($0) } ?? .null, text, rtf, html, png, width, height])
            try trim()
        }
        try load()
    }

    private func trim() throws {
        try database.run("""
            DELETE FROM items WHERE pin IS NULL AND id NOT IN
                (SELECT id FROM items WHERE pin IS NULL ORDER BY copied_at DESC, id DESC LIMIT ?)
            """, [.integer(Int64(limit))])
    }

    public func content(of id: Int64) throws -> ClipContent? {
        guard let row = try database.run("SELECT text, rtf, html, png FROM items WHERE id = ?", [.integer(id)]).first
        else { return nil }
        if let text = row[0].string { return .text(text, rtf: row[1].data, html: row[2].data) }
        return row[3].data.map { .image(png: $0) }
    }

    public func moveToTop(_ id: Int64, at date: Date = Date()) throws {
        try database.run("UPDATE items SET copied_at = ?, copies = copies + 1 WHERE id = ?",
                         [.real(date.timeIntervalSinceReferenceDate), .integer(id)])
        try load()
    }

    public func delete(_ id: Int64) throws {
        try database.run("DELETE FROM items WHERE id = ?", [.integer(id)])
        try load()
    }

    /// Returns false when every letter is already taken.
    @discardableResult
    public func togglePin(_ id: Int64, at date: Date = Date()) throws -> Bool {
        guard let item = items.first(where: { $0.id == id }) else { return false }
        if item.pin == nil {
            let used = Set(items.compactMap(\.pin))
            guard let letter = Self.pinLetters.first(where: { !used.contains($0) }) else { return false }
            try database.run("UPDATE items SET pin = ?, pinned_at = ? WHERE id = ?",
                             [.text(String(letter)), .real(date.timeIntervalSinceReferenceDate), .integer(id)])
        } else {
            try database.transaction {
                try database.run("UPDATE items SET pin = NULL, pinned_at = NULL WHERE id = ?", [.integer(id)])
                try trim()
            }
        }
        try load()
        return true
    }
}
