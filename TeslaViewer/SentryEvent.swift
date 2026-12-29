import Foundation

nonisolated enum ClipSource: CaseIterable, Sendable {
    case sentry
    case saved

    var folderName: String {
        switch self {
        case .sentry: "SentryClips"
        case .saved: "SavedClips"
        }
    }

    var displayName: String {
        switch self {
        case .sentry: "Sentry-Ereignisse"
        case .saved: "Gespeicherte Clips"
        }
    }
}

/// Gleichzeitig aufgenommene Dateien, höchstens eine je Kamera.
nonisolated struct SentryClip: Hashable, Sendable {
    let timestamp: Date
    let cameraURLs: [Camera: URL]
}

/// Ein Ereignisordner. `clips` ist aufsteigend nach Zeit sortiert.
nonisolated struct SentryEvent: Identifiable, Hashable, Sendable {
    let folderURL: URL
    let timestamp: Date
    let triggerTimestamp: Date?
    let city: String?
    let street: String?
    let reason: EventReason
    let thumbnailURL: URL?
    let source: ClipSource
    let clips: [SentryClip]

    var id: URL { folderURL }

    var displayDate: String {
        timestamp.formatted(.dateTime.day().month(.abbreviated).year().hour().minute())
    }

    var displayTime: String {
        timestamp.formatted(.dateTime.hour().minute())
    }

    var displayLocation: String? {
        let parts = [street, city].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
