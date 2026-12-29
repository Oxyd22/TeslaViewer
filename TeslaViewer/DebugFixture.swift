#if DEBUG
import AVFoundation

/// Erzeugt TeslaCam-Ordner mit echten Kurzvideos für Unit- und UI-Tests. Liegt in der App, weil die
/// Sandbox fremde Ordner nicht lesen darf und die App den Ordner so im eigenen Temp-Verzeichnis anlegt.
nonisolated enum DebugFixture: String, CaseIterable {
    /// Zwei Ereignisse: Sentry mit zwei Clips und Auslöser, Gespeichert ohne Front-Kamera.
    case standard
    case empty
    case encrypted
    /// Ein Ereignis, dessen Dateien keine Videos sind.
    case broken

    @concurrent
    func write() async throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "Fixture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        switch self {
        case .standard:
            let sentry = root.appending(path: "SentryClips/2025-12-23_12-00-00")
            try await Self.writeClip(in: sentry, stamp: "2025-12-23_12-00-00", cameras: Camera.allCases, seconds: 4)
            try await Self.writeClip(in: sentry, stamp: "2025-12-23_12-01-00", cameras: Camera.allCases, seconds: 4)
            try Data(#"{"timestamp":"2025-12-23T12:01:02","city":"Berlin","street":"Unter den Linden","reason":"sentry_aware_object_detection"}"#.utf8)
                .write(to: sentry.appending(path: "event.json"))
            let saved = root.appending(path: "SavedClips/2025-12-22_08-30-00")
            try await Self.writeClip(in: saved, stamp: "2025-12-22_08-30-00", cameras: [.back], seconds: 2)
            try Data(#"{"city":"Hamburg","reason":"user_interaction_dashcam_icon_tapped"}"#.utf8)
                .write(to: saved.appending(path: "event.json"))
        case .empty:
            break
        case .encrypted:
            try FileManager.default.createDirectory(
                at: root.appending(path: "EncryptedClips"), withIntermediateDirectories: true
            )
        case .broken:
            let event = root.appending(path: "SentryClips/2025-12-23_12-00-00")
            try FileManager.default.createDirectory(at: event, withIntermediateDirectories: true)
            try Data().write(to: event.appending(path: "2025-12-23_12-00-00-front.mp4"))
        }
        return root
    }

    @concurrent
    static func writeClip(in folder: URL, stamp: String, cameras: [Camera], seconds: Double) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let first = cameras.first else { return }
        let source = folder.appending(path: "\(stamp)-\(first.rawValue).mp4")
        try await writeVideo(to: source, seconds: seconds)
        for camera in cameras.dropFirst() {
            try FileManager.default.copyItem(at: source, to: folder.appending(path: "\(stamp)-\(camera.rawValue).mp4"))
        }
    }

    /// Graues H.264-Video, 160 × 120, 10 Bilder je Sekunde.
    private static func writeVideo(to url: URL, seconds: Double) async throws {
        let size = CVImageSize(width: 160, height: 120)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        ])
        let attributes = CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA), size: size
        )
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: attributes)
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        let pool = try CVMutablePixelBuffer.Pool(pixelBufferAttributes: attributes)
        for frame in 0..<Int(seconds * 10) {
            let buffer = try pool.makeMutablePixelBuffer()
            buffer.withUnsafeBuffer { pixels in
                CVPixelBufferLockBaseAddress(pixels, [])
                memset(CVPixelBufferGetBaseAddress(pixels), 0x80, CVPixelBufferGetDataSize(pixels))
                CVPixelBufferUnlockBaseAddress(pixels, [])
            }
            try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        receiver.finish()
        writer.endSession(atSourceTime: .seconds(seconds))
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }
}
#endif
