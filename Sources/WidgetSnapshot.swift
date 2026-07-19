import Foundation
import Darwin

let kimiHelperAppGroupIdentifier = "PCJ84YD7HQ.com.makerjackie.kimi-quota-lite"
let kimiHelperWidgetKind = "KimiHelperQuotaWidget"

struct WidgetQuotaWindow: Codable, Equatable {
    let id: String
    let name: String
    let planType: String?
    let remainingPercent: Double
    let windowDurationMins: Int?
    let resetsAt: Date?
}

struct WidgetQuotaSnapshot: Codable, Equatable {
    let windows: [WidgetQuotaWindow]
    let resetCredits: Int
    let fetchedAt: Date
}

enum WidgetSnapshotStore {
    private static let fileName = "quota-widget.json"

    static func load() -> WidgetQuotaSnapshot? {
        for url in loadURLs {
            guard let data = try? Data(contentsOf: url),
                  let snapshot = try? decoder.decode(WidgetQuotaSnapshot.self, from: data) else { continue }
            return snapshot
        }
        return nil
    }

    @discardableResult
    static func save(_ snapshot: WidgetQuotaSnapshot) -> Bool {
        guard let data = try? encoder.encode(snapshot) else { return false }
        var saved = false
        for url in saveURLs {
            saved = write(data, to: url) || saved
        }
        return saved
    }

    private static var loadURLs: [URL] {
        uniqueURLs([
            appGroupSnapshotURL,
            applicationSupportSnapshotURL,
            explicitAppGroupSnapshotURL
        ].compactMap { $0 })
    }

    private static var saveURLs: [URL] {
        loadURLs
    }

    private static var appGroupSnapshotURL: URL? {
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: kimiHelperAppGroupIdentifier
        ) {
            return groupURL.appendingPathComponent(fileName)
        }
        return nil
    }

    private static var applicationSupportSnapshotURL: URL {
        return realUserHomeDirectory
            .appendingPathComponent("Library/Application Support/KimiQuotaLite", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    private static var explicitAppGroupSnapshotURL: URL {
        realUserHomeDirectory
            .appendingPathComponent("Library/Group Containers", isDirectory: true)
            .appendingPathComponent(kimiHelperAppGroupIdentifier, isDirectory: true)
            .appendingPathComponent(fileName)
    }

    private static var realUserHomeDirectory: URL {
        if let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: home), isDirectory: true)
        }
        if let home = ProcessInfo.processInfo.environment["HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    private static func uniqueURLs(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        return urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    private static func write(_ data: Data, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
