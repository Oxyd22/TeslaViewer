import CoreMedia
import Foundation

/// Rechnet zwischen Uhrzeiten der Clips und der lückenlosen Abspielzeit eines Ereignisses um.
/// Pausen zwischen Clips und Clips ohne lesbares Video kommen in der Abspielzeit nicht vor.
/// Clipgrenzen sind CMTime: Mit Double überlappen Clips durch Rundung, und am Ende erscheint ein altes Bild.
nonisolated struct EventTimeline: Equatable, Sendable {
    struct Segment: Equatable, Sendable {
        let clipIndex: Int
        let start: CMTime
        let duration: CMTime
        var end: CMTime { start + duration }
    }

    private(set) var segments: [Segment] = []
    private(set) var triggerOffset: Double?

    var duration: Double { segments.last?.end.seconds ?? 0 }
    var clipBoundaries: [Double] { segments.dropFirst().map(\.start.seconds) }

    /// `clips` aufsteigend nach Zeit, Dauer 0 bedeutet: kein lesbares Video.
    init(clips: [(timestamp: Date, duration: CMTime)] = [], trigger: Date? = nil) {
        for (index, clip) in clips.enumerated() {
            guard clip.duration.isNumeric, clip.duration > .zero else { continue }
            segments.append(Segment(clipIndex: index, start: segments.last?.end ?? .zero, duration: clip.duration))
        }
        guard let trigger, !segments.isEmpty else { return }
        guard let segment = segments.last(where: { clips[$0.clipIndex].timestamp <= trigger }) else {
            triggerOffset = 0
            return
        }
        let intoClip = trigger.timeIntervalSince(clips[segment.clipIndex].timestamp)
        triggerOffset = segment.start.seconds + min(intoClip, segment.duration.seconds)
    }
}

nonisolated extension CMTime {
    /// Gemeinsames Raster aller Clips, damit Summen exakt bleiben.
    private static let timelineScale: CMTimeScale = 600

    static func seconds(_ seconds: Double) -> CMTime {
        CMTime(value: CMTimeValue((seconds * Double(timelineScale)).rounded()), timescale: timelineScale)
    }

    /// Auf das Raster abgerundet, damit ein Clip nie über das Ende seiner Datei hinausreicht.
    var snappedToTimeline: CMTime {
        CMTimeConvertScale(self, timescale: Self.timelineScale, method: .roundTowardZero)
    }
}

nonisolated extension Double {
    /// Sekunden als `mm:ss`.
    var clockText: String {
        let seconds = Int(Swift.max(0, self))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
