import Foundation

/// Temporärer TeslaCam-Ordner mit leeren MP4-Dateien, für alles, was nur Namen und event.json liest.
final class TeslaCamFolder {
    static let allCameras = ["front", "back", "left_pillar", "right_pillar", "left_repeater", "right_repeater"]

    let root = FileManager.default.temporaryDirectory.appending(path: "TeslaCam-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func addEvent(
        _ path: String, clips: [String: [String]]? = nil, json: String? = nil
    ) throws -> URL {
        let folder = root.appending(path: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = String(folder.lastPathComponent.prefix(19))
        for (time, cameras) in clips ?? [stamp: Self.allCameras] {
            for camera in cameras { try Data().write(to: folder.appending(path: "\(time)-\(camera).mp4")) }
        }
        if let json { try Data(json.utf8).write(to: folder.appending(path: "event.json")) }
        return folder
    }
}
