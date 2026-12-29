import AVFoundation
import Foundation
import Testing
@testable import TeslaViewer

/// Mit echten Videos. Seriell, damit die Player nicht um den Decoder konkurrieren.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct PlaybackModelTests {
    private let folder: TeslaCamFolder
    private static let stamps = (0..<11).map { "2025-12-23_12-\(String(format: "%02d", $0))-00" }

    init() throws { folder = try TeslaCamFolder() }

    /// Ein Eintrag je Clip: Kamera → Sekunden, 0 ergibt eine leere, unlesbare Datei.
    private func model(_ clips: [[Camera: Double]], trigger: String? = nil) async throws -> PlaybackModel {
        let event = folder.root.appending(path: "SentryClips/\(Self.stamps[0])")
        try FileManager.default.createDirectory(at: event, withIntermediateDirectories: true)
        for (stamp, cameras) in zip(Self.stamps, clips) {
            for (camera, seconds) in cameras {
                if seconds > 0 {
                    try await DebugFixture.writeClip(in: event, stamp: stamp, cameras: [camera], seconds: seconds)
                } else {
                    try Data().write(to: event.appending(path: "\(stamp)-\(camera.rawValue).mp4"))
                }
            }
        }
        if let trigger { try Data(#"{"timestamp":"\#(trigger)"}"#.utf8).write(to: event.appending(path: "event.json")) }
        return PlaybackModel(event: try #require(await EventLoader.scan(root: event).events.first))
    }

    private func wait(_ what: Comment, until condition: () -> Bool) async throws {
        for _ in 0..<250 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), what)
    }

    private func time(_ model: PlaybackModel, _ camera: Camera) throws -> Double {
        try #require(model.players[camera]).currentTime().seconds
    }

    @Test func playsImmediatelyAfterLoading() async throws {
        let model = try await model([[.front: 3, .back: 3, .leftPillar: 3]])
        #expect(model.phase == .idle)
        await model.load()
        #expect(model.phase == .ready)
        #expect(model.duration == 3)
        model.togglePlayback()
        #expect(model.isPlaying)
        try await wait("läuft") { model.currentTime > 0.4 }
        #expect(abs(try time(model, .front) - time(model, .back)) < 0.05)
        model.togglePlayback()
        #expect(!model.isPlaying)
        #expect(model.players.values.allSatisfy { $0.rate == 0 })
    }

    @Test func toggleBeforeReadyDoesNothing() async throws {
        let model = try await model([[.front: 1]])
        model.togglePlayback()
        #expect(!model.isPlaying)
        async let loading: Void = model.load()
        while model.phase == .idle { await Task.yield() }
        model.togglePlayback()
        #expect(!model.isPlaying)
        await loading
        #expect(!model.isPlaying)
    }

    @Test func playsToTheEndAndRestarts() async throws {
        let model = try await model([[.front: 1, .back: 1]])
        await model.load()
        model.togglePlayback()
        try await wait("Ende") { !model.isPlaying }
        #expect(model.currentTime == model.duration)
        model.togglePlayback()
        #expect(model.isPlaying)
        try await wait("läuft erneut") { model.players[.front]?.rate == 1 && model.currentTime < 0.9 }
    }

    @Test func unreadableFrontKeepsTheOtherCameras() async throws {
        let model = try await model([[.front: 2, .back: 2], [.front: 0, .back: 2], [.front: 2, .back: 2]])
        await model.load()
        #expect(model.duration == 6)
        #expect(model.timeline.clipBoundaries == [2, 4])
        let asset = try #require(model.players[.back]?.currentItem?.asset as? AVComposition)
        #expect(asset.tracks.first?.segments.filter { !$0.isEmpty }.count == 3)
    }

    @Test func playsPastTheEndOfAShorterFrontCamera() async throws {
        let model = try await model([[.front: 1, .back: 1], [.back: 2]])
        await model.load()
        #expect(model.duration == 3)
        model.seek(to: 1.5)
        model.togglePlayback()
        try await wait("läuft hinter dem Front-Ende") { model.currentTime > 2 }
        #expect(model.isPlaying)
        #expect(try time(model, .back) > 1.9)

        model.seek(to: 0.2)
        try await wait("Front läuft wieder") { model.players[.front]?.rate == 1 }
    }

    @Test func shorterCameraKeepsItsClipAndTheOthersInSync() async throws {
        let model = try await model([[.front: 2, .back: 1.5], [.front: 2, .back: 2]])
        await model.load()
        #expect(model.duration == 4)
        let asset = try #require(model.players[.back]?.currentItem?.asset as? AVComposition)
        let starts = try #require(asset.tracks.first).segments.filter { !$0.isEmpty }.map(\.timeMapping.target.start.seconds)
        #expect(starts == [0, 2])
    }

    /// Ein Rundungsfehler von einem Tick ließ Clips überlappen, am Ende stand dann ein Bild aus einem früheren Clip.
    @Test func manyClipsJoinWithoutOverlap() async throws {
        let model = try await model(Array(repeating: [.front: 1.1], count: 11))
        await model.load()
        let asset = try #require(model.players[.front]?.currentItem?.asset as? AVComposition)
        let segments = try #require(asset.tracks.first).segments.map(\.timeMapping.target)
        #expect(segments.count == 11)
        #expect(segments.map(\.duration.value) == Array(repeating: 660, count: 11))
        #expect(zip(segments, segments.dropFirst()).allSatisfy { $0.end == $1.start })
    }

    @Test func onlyUnreadableFilesFail() async throws {
        let model = try await model([[.front: 0, .back: 0]])
        await model.load()
        #expect(model.phase == .failed)
        #expect(model.players.isEmpty)
        model.togglePlayback()
        #expect(!model.isPlaying)
    }

    @Test func seekStepAndTrigger() async throws {
        let model = try await model([[.front: 2], [.front: 2]], trigger: "2025-12-23T12:01:01")
        await model.load()
        model.jumpToTrigger()
        #expect(model.currentTime == 3)
        model.step(by: -1)
        model.step(by: -1)
        #expect(model.currentTime == 1)
        try await wait("Player folgt") { abs(((try? time(model, .front)) ?? 0) - 1) < 0.01 }
        model.seek(to: -4)
        #expect(model.currentTime == 0)
        model.seek(to: 99)
        #expect(model.currentTime == 4)
    }

    @Test func scrubbingWhilePlayingResumesAfterwards() async throws {
        let model = try await model([[.front: 5]])
        await model.load()
        model.togglePlayback()
        model.scrub(to: 1)
        model.scrub(to: 2)
        #expect(model.currentTime == 2)
        model.seek(to: 2.5)
        try await wait("läuft weiter") { model.currentTime > 2.8 }
        #expect(model.isPlaying)
    }

    @Test func holdingTheScrubberAtTheEndKeepsPlaying() async throws {
        let model = try await model([[.front: 3]])
        await model.load()
        model.togglePlayback()
        try await wait("läuft") { model.currentTime > 0.2 }
        model.scrub(to: 2.6)
        try await Task.sleep(for: .seconds(1))
        #expect(model.currentTime == 2.6)
        #expect(model.isPlaying)
        model.seek(to: 1)
        try await wait("läuft weiter") { model.currentTime > 1.3 }
        #expect(model.isPlaying)
    }

    @Test func seekingToTheEndWhilePlayingStops() async throws {
        let model = try await model([[.front: 2]])
        await model.load()
        model.togglePlayback()
        model.seek(to: 2)
        try await wait("gestoppt") { !model.isPlaying }
        #expect(model.currentTime == 2)
    }

    @Test func abandonedLoadPublishesNothing() async throws {
        let model = try await model([[.front: 1, .back: 1], [.front: 1]])
        let task = Task { await model.load() }
        while model.phase == .idle { await Task.yield() }
        model.tearDown()
        await task.value
        #expect(model.phase == .idle)
        #expect(model.players.isEmpty)

        async let first: Void = model.load()
        async let second: Void = model.load()
        _ = await (first, second)
        #expect(model.phase == .ready)
        #expect(model.duration == 2)
    }

    @Test func modelIsReleasedWithoutTearDown() async throws {
        var model: PlaybackModel? = try await model([[.front: 1]])
        await model?.load()
        model?.togglePlayback()
        weak let released = model
        model = nil
        try await wait("freigegeben") { released == nil }
    }

    @Test func longestCameraKeepsTheClock() {
        #expect(PlaybackModel.clockCamera(ends: [.back: 3, .front: 3]) == .front)
        #expect(PlaybackModel.clockCamera(ends: [.back: 3, .front: 1]) == .back)
        #expect(PlaybackModel.clockCamera(ends: [:]) == nil)
    }
}
