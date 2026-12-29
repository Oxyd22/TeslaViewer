import Foundation
import Testing
@testable import TeslaViewer

@MainActor
struct EventLibraryTests {
    private let suite = "EventLibraryTests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }

    private func event(_ name: String, _ seconds: Double, _ source: ClipSource = .sentry) -> SentryEvent {
        SentryEvent(folderURL: URL(filePath: "/x/\(name)"), timestamp: Date(timeIntervalSince1970: seconds),
                    triggerTimestamp: nil, city: nil, street: nil, reason: .generic, thumbnailURL: nil,
                    source: source, clips: [])
    }

    private func library(_ scan: @escaping EventLibrary.Scanner) -> EventLibrary {
        EventLibrary(store: FolderStore(defaults: defaults), scan: scan)
    }

    @Test func loadingSelectsTheNewestEvent() async {
        let events = [event("b", 200), event("a", 100, .saved)]
        let library = library { _ in .init(events: events, skippedEncrypted: true) }
        #expect(library.phase == .noFolder)
        await library.load(URL(filePath: "/x"))
        #expect(library.phase == .loaded)
        #expect(library.selectedEvent == events[0])
        #expect(library.skippedEncrypted)
        library.selection = events[1].id
        #expect(library.selectedEvent == events[1])
    }

    @Test func unreadableFolderIsReported() async {
        let library = library { _ in .init(isUnreadable: true) }
        await library.load(URL(filePath: "/x"))
        #expect(library.phase == .unreadable)
        #expect(library.selectedEvent == nil)
    }

    @Test func slowOlderScanDoesNotReplaceTheNewerFolder() async {
        let old = event("alt", 1), new = event("neu", 2)
        let (gate, open) = AsyncStream<Void>.makeStream()
        let library = library { url in
            guard url.lastPathComponent == "alt" else { return .init(events: [new]) }
            for await _ in gate { break }
            return .init(events: [old])
        }
        let first = Task { await library.load(URL(filePath: "/alt")) }
        while library.phase != .loading { await Task.yield() }
        await library.load(URL(filePath: "/neu"))
        open.yield()
        await first.value
        #expect(library.selectedEvent == new)
        #expect(library.phase == .loaded)
    }

    @Test func groupsBySourceAndDay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let day = 86_400.0
        let events = [event("d", 2 * day + 9), event("c", day + 5), event("s", day + 3, .saved), event("b", day + 1), event("a", 7)]
        let sections = EventLibrary.sections(of: events, calendar: utc)
        #expect(sections.map(\.source) == [.sentry, .saved])
        #expect(sections[0].days.map { $0.events.map(\.folderURL.lastPathComponent) } == [["d"], ["c", "b"], ["a"]])
        #expect(EventLibrary.sections(of: []).isEmpty)
    }

    @Test func restoreDistinguishesNothingFromUnavailable() async {
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FolderStore(defaults: defaults)
        #expect(store.restore() == .none)
        defaults.set(Data([1, 2, 3]), forKey: FolderStore.bookmarkKey)
        #expect(store.restore() == .unavailable)
        let library = library { _ in .init() }
        await library.restore()
        #expect(library.phase == .unreadable)
    }
}
