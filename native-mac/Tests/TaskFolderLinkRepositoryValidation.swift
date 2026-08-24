import Foundation

extension JSONEncoder {
    static var planner: JSONEncoder { JSONEncoder() }
}

extension JSONDecoder {
    static var planner: JSONDecoder { JSONDecoder() }
}

@main
struct TaskFolderLinkRepositoryValidation {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("seqra-task-folder-\(UUID().uuidString)", isDirectory: true)
        let databaseURL = root.appendingPathComponent("validation.sqlite")
        let firstFolder = root.appendingPathComponent("first", isDirectory: true)
        let secondFolder = root.appendingPathComponent("second", isDirectory: true)
        try FileManager.default.createDirectory(at: firstFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let database = SQLiteDatabase(databaseURL: databaseURL)
        let repository = try SQLitePlannerRepository(database: database)
        var task = PlannerTask(
            id: UUID(),
            title: "Folder validation",
            owner: "我",
            start: date(2026, 8, 24),
            end: date(2026, 8, 24),
            order: 0,
            priority: .medium,
            status: .todo,
            noteColor: .paper,
            note: "",
            deletedAt: nil
        )
        try repository.saveTask(task)

        try require(try repository.taskFolderURL(for: task.id) == nil, "new task unexpectedly has a folder link")
        try repository.saveTaskFolderURL(firstFolder, for: task.id)
        try require(try repository.taskFolderURL(for: task.id)?.standardizedFileURL == firstFolder.standardizedFileURL,
                    "folder link did not persist")

        try repository.saveTaskFolderURL(secondFolder, for: task.id)
        try require(try repository.taskFolderURL(for: task.id)?.standardizedFileURL == secondFolder.standardizedFileURL,
                    "folder relink did not replace the local mapping")

        // A remote/local task update uses the task table only. The device-local
        // folder association must survive it unchanged.
        task.title = "Updated task payload"
        task.version += 1
        try repository.saveTask(task)
        try require(try repository.taskFolderURL(for: task.id)?.standardizedFileURL == secondFolder.standardizedFileURL,
                    "task persistence overwrote the local folder link")

        try FileManager.default.removeItem(at: secondFolder)
        let missingURL = try repository.taskFolderURL(for: task.id)
        try require(missingURL?.standardizedFileURL == secondFolder.standardizedFileURL,
                    "missing directory must retain its link so the UI can offer relink/remove")

        try repository.saveTaskFolderURL(firstFolder, for: task.id)
        try require(try repository.taskFolderURL(for: task.id)?.standardizedFileURL == firstFolder.standardizedFileURL,
                    "relink after a missing directory failed")

        let payload = try JSONEncoder().encode(ServerTaskDTO.from(task))
        let payloadText = String(decoding: payload, as: UTF8.self)
        try require(!payloadText.localizedCaseInsensitiveContains("folder")
                    && !payloadText.localizedCaseInsensitiveContains("bookmark")
                    && !payloadText.contains(firstFolder.path),
                    "folder information leaked into the task sync DTO")

        try repository.removeTaskFolderURL(for: task.id)
        try require(try repository.taskFolderURL(for: task.id) == nil, "folder link removal failed")
        try database.close()

        print("Task folder validation passed: unbound, bound, missing, relink, task-update preservation, payload isolation and remove")
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.planner.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw ValidationError.failed(message) }
    }

    private enum ValidationError: Error {
        case failed(String)
    }
}
