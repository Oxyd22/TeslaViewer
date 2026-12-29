import Foundation
import Testing
@testable import TeslaViewer

struct EventLoaderTests {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    private let folder: TeslaCamFolder

    init() throws { folder = try TeslaCamFolder() }

    private func scan(_ path: String = "") async -> EventLoader.ScanResult {
        await EventLoader.scan(root: path.isEmpty ? folder.root : folder.root.appending(path: path), timeZone: berlin)
    }

    @Test func rootContainsBothSources() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00",
                            json: #"{"timestamp":"2025-12-23T12:00:05","city":"Berlin","street":"Ring","reason":"sentry_aware_object_detection"}"#)
        try folder.addEvent("SavedClips/2025-12-24_09-00-00", json: #"{"city":"Hamburg"}"#)

        let result = await scan()
        #expect(result.events.map(\.source) == [.saved, .sentry])
        let sentry = try #require(result.events.last)
        #expect(sentry.city == "Berlin")
        #expect(sentry.displayLocation == "Ring, Berlin")
        #expect(sentry.reason == .objectDetected)
        #expect(sentry.triggerTimestamp == sentry.timestamp + 5)
        #expect(sentry.clips.first.map { Set($0.cameraURLs.keys) } == Set(Camera.allCases))
        #expect(!result.skippedEncrypted && !result.isUnreadable)
    }

    @Test(arguments: ["SentryClips", "SavedClips", "Kopie vom Stick"])
    func everyFolderTypeIsSortedNewestFirst(name: String) async throws {
        for day in ["05", "22", "01", "17", "09", "28", "12"] {
            try folder.addEvent("\(name)/2025-12-\(day)_12-00-00")
        }
        let events = await scan(name).events
        #expect(events.count == 7)
        #expect(events.map(\.timestamp) == events.map(\.timestamp).sorted(by: >))
        #expect(events.allSatisfy { $0.source == (name == "SavedClips" ? .saved : .sentry) })
    }

    @Test(arguments: [("SentryClips", ClipSource.sentry), ("SavedClips", .saved), ("Sonstiges", .sentry)])
    func singleEventFolderTakesSourceFromParent(parent: String, source: ClipSource) async throws {
        let event = try folder.addEvent("\(parent)/2025-12-23_12-00-00")
        let result = await EventLoader.scan(root: event, timeZone: berlin)
        #expect(result.events.map(\.source) == [source])
        #expect(result.events.first?.folderURL == event)
    }

    @Test func encryptedClipsAreReportedNotRead() async throws {
        try folder.addEvent("EncryptedClips/2025-12-23_12-00-00")
        let result = await scan()
        #expect(result.skippedEncrypted)
        #expect(result.events.isEmpty)
        #expect(!result.isUnreadable)
    }

    @Test func missingFolderIsNotAnEmptyFolder() async {
        #expect(await scan("gibt-es-nicht").isUnreadable)
        #expect(await scan() == EventLoader.ScanResult())
    }

    @Test func clipsAreSortedAndMayMissCameras() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00", clips: [
            "2025-12-23_12-01-00": ["front"], "2025-12-23_12-00-00": ["front", "back"],
        ])
        let clips = try #require(await scan().events.first).clips
        #expect(clips.map { Set($0.cameraURLs.keys) } == [[.front, .back], [.front]])
    }

    @Test func foreignFilesAreNoCameras() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00",
                            clips: ["2025-12-23_12-00-00": ["front", "front (1)", "innenraum"], "notiz": ["front"]])
        let event = try #require(await scan().events.first)
        #expect(event.clips.map(\.cameraURLs.count) == [1])
    }

    @Test func unexpectedJSONKeepsReadableFields() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00",
                            json: #"{"timestamp":"2025-12-23T12:00:57","city":5,"street":" ","reason":"sentry_aware_collision"}"#)
        let event = try #require(await scan().events.first)
        #expect(event.triggerTimestamp == event.timestamp + 57)
        #expect(event.reason == .collision)
        #expect(event.displayLocation == nil)
    }

    @Test func brokenJSONStillGivesAnEvent() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00", json: "{")
        let event = try #require(await scan().events.first)
        #expect(event.reason == .generic)
        #expect(event.triggerTimestamp == nil)
    }

    @Test func eventsAreEqualAcrossScans() async throws {
        try folder.addEvent("SentryClips/2025-12-23_12-00-00")
        #expect(await scan() == scan())
    }

    @Test(arguments: [
        ("2025-12-23_12-00-00", 1_766_487_600.0), ("2025-12-23T12:00:00", 1_766_487_600),
        ("2025-12-23_12-00-00 Parkhaus", 1_766_487_600), ("2025-13-01_12-00-00", nil),
        ("2025-02-30_12-00-00", nil), ("2025-12-23_24-00-00", nil), ("2025-12-23", nil), ("SentryClips", nil),
        ("2025-03-30_02-30-00", 1_743_298_200),
    ] as [(String, Double?)])
    func parsesTimestamps(text: String, seconds: Double?) {
        #expect(EventLoader.parseTimestamp(text, timeZone: berlin)?.timeIntervalSince1970 == seconds)
    }
}
