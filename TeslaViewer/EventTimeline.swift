import Foundation

/// Rechnet zwischen Uhrzeiten der Clips und der lückenlosen Abspielzeit eines Ereignisses um.
/// Pausen zwischen Clips und Clips ohne lesbares Video kommen in der Abspielzeit nicht vor.
nonisolated struct EventTimeline: Equatable, Sendable {
    struct Segment: Equatable, Sendable {
        let clipIndex: Int
        let start: Double
        let duration: Double
        var end: Double { start + duration }
    }

    /// Dauern liegen auf diesem Raster, damit Segmente als CMTime exakt aneinanderstoßen.
    static let timescale: Int32 = 600

    private(set) var segments: [Segment] = []
    private(set) var triggerOffset: Double?

    var duration: Double { segments.last?.end ?? 0 }
    var clipBoundaries: [Double] { segments.dropFirst().map(\.start) }

    /// `clips` aufsteigend nach Zeit, Dauer 0 bedeutet: kein lesbares Video.
    init(clips: [(timestamp: Date, duration: Double)] = [], trigger: Date? = nil) {
        for (index, clip) in clips.enumerated() {
            let duration = Self.snapped(clip.duration)
            guard duration > 0 else { continue }
            segments.append(Segment(clipIndex: index, start: self.duration, duration: duration))
        }
        guard let trigger, !segments.isEmpty else { return }
        guard let segment = segments.last(where: { clips[$0.clipIndex].timestamp <= trigger }) else {
            triggerOffset = 0
            return
        }
        let intoClip = trigger.timeIntervalSince(clips[segment.clipIndex].timestamp)
        triggerOffset = segment.start + min(intoClip, segment.duration)
    }

    static func snapped(_ seconds: Double) -> Double {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return (seconds * Double(timescale)).rounded(.down) / Double(timescale)
    }
}

nonisolated extension Double {
    /// Sekunden als `mm:ss`.
    var clockText: String {
        let seconds = Int(Swift.max(0, self))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
