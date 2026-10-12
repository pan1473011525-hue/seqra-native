import Foundation

enum AppBrand {
    static let nameCN = "序格"
    static let nameEN = "Seqra"
    // Generated from native-mac/version.json by npm run sync:version.
    static let version = "2.8.1"

    // Debug builds use an isolated store. This prevents exploratory debug tests
    // from mutating the Release user's database and its sync tombstones.
    #if DEBUG
    static let applicationSupportDirectoryName = "\(nameEN)-Debug"
    static let desktopSyncPort = 13100
    static let lanSyncPort = 13101
    #else
    static let applicationSupportDirectoryName = nameEN
    static let desktopSyncPort = 3100
    static let lanSyncPort = 3101
    #endif
    // Legacy compatibility: keep old product paths and keys readable for safe in-place upgrades.
    static let legacyApplicationSupportDirectoryName = "小马排期"

    static let sqliteFileName = "seqra.sqlite"
    static let legacySQLiteFileName = "xiaoma-planner.sqlite"
    static let legacyJSONFileName = "native-planner.json"

    static let serverDefaultsKey = "seqra.serverBaseURL"
    static let legacyServerDefaultsKey = "xiaomaPlanner.serverBaseURL"
    static let serverServiceName = "seqra-lan-server"
    static let legacyServerServiceName = "xiaoma-planner-lan-server"

    static var supportDirectoryURL: URL {
        applicationSupportBaseURL
            .appendingPathComponent(applicationSupportDirectoryName, isDirectory: true)
    }

    static var syncLogDirectoryURL: URL {
        supportDirectoryURL.appendingPathComponent("logs", isDirectory: true)
    }

    static var syncServerEnvironment: [String: String] {
        ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin:\(NSHomeDirectory())/.local/bin",
         "HOME": NSHomeDirectory(), "PORT": String(desktopSyncPort), "LAN_PORT": String(lanSyncPort),
         "SEQRA_DATA_DIR": supportDirectoryURL.path]
    }

    static var legacySupportDirectoryURL: URL {
        applicationSupportBaseURL
            .appendingPathComponent(legacyApplicationSupportDirectoryName, isDirectory: true)
    }

    private static var applicationSupportBaseURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
    }
}

enum AppBrandMigration {
    static func migrateSupportDirectoryIfNeeded(fileManager: FileManager = .default) {
        #if DEBUG
        // Never seed a debug sandbox from the user's legacy Release data.
        // The debug bundle has its own defaults and data store by design.
        return
        #else
        let newDirectory = AppBrand.supportDirectoryURL
        let legacyDirectory = AppBrand.legacySupportDirectoryURL

        guard !fileManager.fileExists(atPath: newDirectory.path),
              fileManager.fileExists(atPath: legacyDirectory.path) else {
            migrateLegacyServerDefaultsIfNeeded()
            return
        }

        do {
            try fileManager.createDirectory(
                at: newDirectory.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try fileManager.copyItem(at: legacyDirectory, to: newDirectory)
            try migrateSQLiteFileNames(in: newDirectory, fileManager: fileManager)
            NSLog("[SeqraMigration] Copied legacy support directory to: \(newDirectory.path)")
        } catch {
            NSLog("[SeqraMigration] Failed to copy legacy support directory: \(error.localizedDescription)")
        }

        migrateLegacyServerDefaultsIfNeeded()
        #endif
    }

    private static func migrateSQLiteFileNames(in directory: URL, fileManager: FileManager) throws {
        let pairs = [
            (AppBrand.legacySQLiteFileName, AppBrand.sqliteFileName),
            ("\(AppBrand.legacySQLiteFileName)-wal", "\(AppBrand.sqliteFileName)-wal"),
            ("\(AppBrand.legacySQLiteFileName)-shm", "\(AppBrand.sqliteFileName)-shm")
        ]

        for pair in pairs {
            let legacyURL = directory.appendingPathComponent(pair.0)
            let newURL = directory.appendingPathComponent(pair.1)
            guard fileManager.fileExists(atPath: legacyURL.path),
                  !fileManager.fileExists(atPath: newURL.path) else {
                continue
            }
            try fileManager.copyItem(at: legacyURL, to: newURL)
        }
    }

    private static func migrateLegacyServerDefaultsIfNeeded() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: AppBrand.serverDefaultsKey) == nil,
              let legacyValue = defaults.string(forKey: AppBrand.legacyServerDefaultsKey) else {
            return
        }
        defaults.set(legacyValue, forKey: AppBrand.serverDefaultsKey)
    }
}
