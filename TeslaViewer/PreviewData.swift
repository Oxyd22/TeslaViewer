import Foundation

// Nicht auf DEBUG beschränken: #Preview wird auch im Release-Build übersetzt.
extension SentryEvent {
    static let preview = sample("2025-12-23_12-00-00", at: 1_766_487_600, city: "Berlin",
                                street: "Unter den Linden", reason: .objectDetected, source: .sentry)

    static let previewList: [SentryEvent] = [
        preview,
        sample("2025-12-22_08-30-00", at: 1_766_388_600, city: "München", reason: .collision, source: .sentry),
        sample("2025-12-21_14-15-00", at: 1_766_322_900, city: "Hamburg", reason: .manuallySaved, source: .saved),
    ]

    private static func sample(
        _ folder: String, at seconds: TimeInterval, city: String, street: String? = nil,
        reason: EventReason, source: ClipSource
    ) -> SentryEvent {
        let start = Date(timeIntervalSince1970: seconds)
        return SentryEvent(
            folderURL: URL(filePath: "/tmp/\(folder)"), timestamp: start, triggerTimestamp: start + 57,
            city: city, street: street, reason: reason, thumbnailURL: nil, source: source,
            clips: [SentryClip(timestamp: start, cameraURLs: [:]), SentryClip(timestamp: start + 60, cameraURLs: [:])]
        )
    }
}
