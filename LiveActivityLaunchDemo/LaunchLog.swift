import Foundation
import os
import UIKit

/// Records every app lifecycle callback to os_log and to a file in the app container,
/// so a launch that happened in the background (with no UI) can be seen on the next open.
enum LaunchLog {
    static let subsystem = "com.example.LiveActivityLaunchDemo"
    static let didChange = Notification.Name("LaunchLogDidChange")

    struct Entry: Codable {
        let timestamp: Date
        let pid: Int32
        let event: String
        let applicationState: String
        let details: String
    }

    private static let logger = Logger(subsystem: subsystem, category: "lifecycle")
    private static let fileQueue = DispatchQueue(label: "LaunchLog.file")
    private static let fileURL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("launch-log.jsonl")

    /// Call on the main thread (reads `UIApplication.shared.applicationState`).
    static func record(_ event: String, details: String = "") {
        let entry = Entry(timestamp: Date(),
                          pid: ProcessInfo.processInfo.processIdentifier,
                          event: event,
                          applicationState: describe(UIApplication.shared.applicationState),
                          details: details)
        logger.log("\(entry.event, privacy: .public) pid=\(entry.pid, privacy: .public) applicationState=\(entry.applicationState, privacy: .public) \(entry.details, privacy: .public)")
        fileQueue.sync {
            append(entry)
        }
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static func entries() -> [Entry] {
        fileQueue.sync {
            guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else {
                return []
            }
            let decoder = JSONDecoder()
            return text.split(separator: "\n").compactMap { line in
                try? decoder.decode(Entry.self, from: Data(line.utf8))
            }
        }
    }

    static func clear() {
        fileQueue.sync {
            try? FileManager.default.removeItem(at: fileURL)
        }
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static func describe(_ launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> String {
        guard let launchOptions else {
            return "launchOptions=nil"
        }
        guard !launchOptions.isEmpty else {
            return "launchOptions={} (empty)"
        }
        let pairs = launchOptions
            .map { "\($0.key.rawValue): \($0.value)" }
            .sorted()
            .joined(separator: ", ")
        return "launchOptions={\(pairs)}"
    }

    static func describe(_ state: UIApplication.State) -> String {
        switch state {
        case .active:
            return "active"
        case .inactive:
            return "inactive"
        case .background:
            return "background"
        @unknown default:
            return "unknown(\(state.rawValue))"
        }
    }

    private static func append(_ entry: Entry) {
        guard var data = try? JSONEncoder().encode(entry) else {
            return
        }
        data.append(contentsOf: "\n".utf8)
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL)
        }
    }
}
