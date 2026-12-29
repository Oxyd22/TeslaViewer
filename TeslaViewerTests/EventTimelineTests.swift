import CoreMedia
import Foundation
import Testing
@testable import TeslaViewer

struct EventTimelineTests {
    private static let start = Date(timeIntervalSince1970: 0)

    private func timeline(_ clips: [(Double, Double)], trigger: Double? = nil) -> EventTimeline {
        EventTimeline(clips: clips.map { (Self.start + $0.0, $0.1.isNaN ? .invalid : .seconds($0.1)) }, trigger: trigger.map { Self.start + $0 })
    }

    @Test func joinsClipsWithoutGaps() {
        let timeline = timeline([(0, 3), (60, 4), (120, 5)])
        #expect(timeline.segments.map(\.start.seconds) == [0, 3, 7])
        #expect(timeline.duration == 12)
        #expect(timeline.clipBoundaries == [3, 7])
    }

    @Test func skipsUnreadableClips() {
        let timeline = timeline([(0, 3), (60, 0), (120, .nan), (180, 5)])
        #expect(timeline.segments.map(\.clipIndex) == [0, 3])
        #expect(timeline.clipBoundaries == [3])
        #expect(self.timeline([(0, 0)], trigger: 1) == EventTimeline())
    }

    @Test(arguments: [
        (-5.0, 0.0), (2, 2), (30, 3), (61, 4), (500, 6),
    ])
    func mapsTriggerAcrossRecordingGaps(trigger: Double, offset: Double) {
        #expect(timeline([(0, 3), (60, 3)], trigger: trigger).triggerOffset == offset)
    }

    /// Auch ungerade Bildraten (36 Bilder/s) ergeben lückenlose Clips im gemeinsamen Raster.
    @Test func clipsTouchExactly() {
        for frames in 1...2200 {
            let duration = CMTime(value: CMTimeValue(frames), timescale: 36).snappedToTimeline
            let timeline = EventTimeline(clips: Array(repeating: (Self.start, duration), count: 11))
            #expect(timeline.segments.last?.end.value == duration.value * 11)
            #expect(duration.seconds <= Double(frames) / 36)
        }
    }

    @Test(arguments: [(0.0, "00:00"), (-3, "00:00"), (59.9, "00:59"), (61, "01:01"), (6000, "100:00")])
    func clockText(seconds: Double, text: String) {
        #expect(seconds.clockText == text)
    }
}
