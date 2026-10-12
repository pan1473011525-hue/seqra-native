import Foundation
import SQLite3

final class SQLiteTaskCanvasRepository: TaskCanvasRepository {
    enum RepositoryError: Error {
        case databaseUnavailable
        case prepareFailed(String)
        case stepFailed(String)
        case bindFailed(String)
        case invalidItemType(String)
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let database: SQLiteDatabase

    init(database: SQLiteDatabase = SQLiteDatabase()) throws {
        self.database = database
        try database.open()
    }

    func loadItems(taskId: UUID) throws -> [TaskCanvasItem] {
        let sql = """
        SELECT id, task_id, item_type, text_content, image_path,
               x, y, width, height, z_index, rotation,
               text_font_size, text_color, text_bold, text_italic, text_alignment,
               group_id, created_at, updated_at, deleted_at
        FROM task_canvas_items
        WHERE task_id = ? AND deleted_at IS NULL
        ORDER BY z_index ASC, created_at ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(taskId.uuidString, to: statement, at: 1)

        var items: [TaskCanvasItem] = []
        while try nextRow(statement) {
            guard let id = UUID(uuidString: requiredText(statement, 0)),
                  let storedTaskID = UUID(uuidString: requiredText(statement, 1)) else {
                NSLog("[SQLiteTaskCanvas] Skipping invalid identity: %@", requiredText(statement, 0))
                continue
            }
            let rawType = requiredText(statement, 2)
            guard let itemType = TaskCanvasItemType(rawValue: rawType) else {
                throw RepositoryError.invalidItemType(rawType)
            }

            items.append(TaskCanvasItem(
                id: id,
                taskId: storedTaskID,
                itemType: itemType,
                textContent: optionalText(statement, 3),
                imagePath: optionalText(statement, 4),
                x: sqlite3_column_double(statement, 5),
                y: sqlite3_column_double(statement, 6),
                width: sqlite3_column_double(statement, 7),
                height: sqlite3_column_double(statement, 8),
                zIndex: Int(sqlite3_column_int(statement, 9)),
                rotation: sqlite3_column_double(statement, 10),
                textFontSize: sqlite3_column_double(statement, 11),
                textColor: requiredText(statement, 12),
                textBold: sqlite3_column_int(statement, 13) != 0,
                textItalic: sqlite3_column_int(statement, 14) != 0,
                textAlignment: requiredText(statement, 15),
                groupId: optionalText(statement, 16).flatMap(UUID.init(uuidString:)),
                createdAt: try decodeDate(requiredText(statement, 17)),
                updatedAt: try decodeDate(requiredText(statement, 18)),
                deletedAt: try optionalText(statement, 19).map(decodeDate)
            ))
        }

        return items
    }

    func saveItem(_ item: TaskCanvasItem) throws {
        let sql = """
        INSERT INTO task_canvas_items (
            id, task_id, item_type, text_content, image_path,
            x, y, width, height, z_index, rotation,
            text_font_size, text_color, text_bold, text_italic, text_alignment,
            group_id, created_at, updated_at, deleted_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            task_id = excluded.task_id,
            item_type = excluded.item_type,
            text_content = excluded.text_content,
            image_path = excluded.image_path,
            x = excluded.x,
            y = excluded.y,
            width = excluded.width,
            height = excluded.height,
            z_index = excluded.z_index,
            rotation = excluded.rotation,
            text_font_size = excluded.text_font_size,
            text_color = excluded.text_color,
            text_bold = excluded.text_bold,
            text_italic = excluded.text_italic,
            text_alignment = excluded.text_alignment,
            group_id = excluded.group_id,
            updated_at = excluded.updated_at,
            deleted_at = excluded.deleted_at;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(item.id.uuidString, to: statement, at: 1)
        try bind(item.taskId.uuidString, to: statement, at: 2)
        try bind(item.itemType.rawValue, to: statement, at: 3)
        try bind(item.textContent, to: statement, at: 4)
        try bind(item.imagePath, to: statement, at: 5)
        try bind(item.x, to: statement, at: 6)
        try bind(item.y, to: statement, at: 7)
        try bind(item.width, to: statement, at: 8)
        try bind(item.height, to: statement, at: 9)
        try bind(item.zIndex, to: statement, at: 10)
        try bind(item.rotation, to: statement, at: 11)
        try bind(item.textFontSize, to: statement, at: 12)
        try bind(item.textColor, to: statement, at: 13)
        try bind(item.textBold ? 1 : 0, to: statement, at: 14)
        try bind(item.textItalic ? 1 : 0, to: statement, at: 15)
        try bind(item.textAlignment, to: statement, at: 16)
        try bind(item.groupId?.uuidString, to: statement, at: 17)
        try bind(date: item.createdAt, to: statement, at: 18)
        try bind(date: item.updatedAt, to: statement, at: 19)
        try bind(date: item.deletedAt, to: statement, at: 20)
        try stepDone(statement)
    }

    func updateItems(_ items: [TaskCanvasItem]) throws {
        try transaction {
            for item in items {
                try saveItem(item)
            }
        }
    }

    func deleteItem(id: UUID) throws {
        let sql = """
        UPDATE task_canvas_items
        SET deleted_at = ?, updated_at = ?
        WHERE id = ?;
        """
        let now = Date()
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        try bind(date: now, to: statement, at: 1)
        try bind(date: now, to: statement, at: 2)
        try bind(id.uuidString, to: statement, at: 3)
        try stepDone(statement)
    }

    private func transaction(_ work: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try work()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func execute(_ sql: String) throws {
        do {
            try database.execute(sql)
        } catch {
            throw RepositoryError.stepFailed(error.localizedDescription)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        guard let connection = database.connection else {
            throw RepositoryError.databaseUnavailable
        }

        var statement: OpaquePointer?
        if sqlite3_prepare_v2(connection, sql, -1, &statement, nil) != SQLITE_OK {
            throw RepositoryError.prepareFailed(lastErrorMessage)
        }
        return statement
    }

    private func nextRow(_ statement: OpaquePointer?) throws -> Bool {
        let code = sqlite3_step(statement)
        guard code == SQLITE_ROW || code == SQLITE_DONE else {
            throw RepositoryError.stepFailed("SQLite read failed (code \(code)): \(lastErrorMessage)")
        }
        return code == SQLITE_ROW
    }

    private func stepDone(_ statement: OpaquePointer?) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw RepositoryError.stepFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: String?, to statement: OpaquePointer?, at index: Int32) throws {
        let result: Int32
        if let value {
            result = sqlite3_bind_text(statement, index, value, -1, Self.transient)
        } else {
            result = sqlite3_bind_null(statement, index)
        }
        guard result == SQLITE_OK else {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: Int, to statement: OpaquePointer?, at index: Int32) throws {
        guard sqlite3_bind_int(statement, index, Int32(value)) == SQLITE_OK else {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(_ value: Double, to statement: OpaquePointer?, at index: Int32) throws {
        guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else {
            throw RepositoryError.bindFailed(lastErrorMessage)
        }
    }

    private func bind(date: Date?, to statement: OpaquePointer?, at index: Int32) throws {
        try bind(date.map { SyncTimestamp.string(from: $0) }, to: statement, at: index)
    }

    private func requiredText(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let cString = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: cString)
    }

    private func optionalText(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return requiredText(statement, index)
    }

    private func decodeDate(_ text: String) throws -> Date {
        try SyncTimestamp.date(from: text, field: "SQLite.canvas.timestamp")
    }

    private var lastErrorMessage: String {
        guard let connection = database.connection, let message = sqlite3_errmsg(connection) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }
}
