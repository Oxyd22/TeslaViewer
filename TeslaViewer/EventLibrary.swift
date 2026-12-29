import Foundation
import Observation

/// Der geöffnete Ordner eines Fensters: Ladezustand, gegliederte Ereignisse und Auswahl.
@Observable
final class EventLibrary {
    enum Phase { case noFolder, loading, loaded, unreadable }

    struct DaySection: Identifiable, Equatable {
        let day: Date
        let events: [SentryEvent]
        var id: Date { day }
    }

    struct SourceSection: Identifiable, Equatable {
        let source: ClipSource
        let days: [DaySection]
        var id: ClipSource { source }
    }

    typealias Scanner = (URL) async -> EventLoader.ScanResult

    private(set) var phase = Phase.noFolder
    private(set) var sections: [SourceSection] = []
    private(set) var skippedEncrypted = false
    var selection: SentryEvent.ID?

    var selectedEvent: SentryEvent? { events.first { $0.id == selection } }

    private var events: [SentryEvent] = []
    private var loadTask: Task<Void, Never>?
    private let store: FolderStore
    private let scan: Scanner

    init(store: FolderStore = FolderStore(), scan: @escaping Scanner = { await EventLoader.scan(root: $0) }) {
        self.store = store
        self.scan = scan
    }

    isolated deinit { loadTask?.cancel() }

    func restore() async {
        switch store.restore() {
        case .none: break
        case .unavailable: phase = .unreadable
        case .folder(let url): await load(url)
        }
    }

    func open(_ url: URL) async {
        store.open(url)
        await load(url)
    }

    /// Ein neuer Ordner bricht den laufenden Scan ab, dessen Ergebnis verfällt.
    func load(_ url: URL) async {
        loadTask?.cancel()
        phase = .loading
        events = []
        sections = []
        selection = nil
        let task = Task {
            let result = await scan(url)
            guard !Task.isCancelled else { return }
            events = result.events
            sections = Self.sections(of: result.events)
            skippedEncrypted = result.skippedEncrypted
            selection = result.events.first?.id
            phase = result.isUnreadable ? .unreadable : .loaded
        }
        loadTask = task
        await task.value
    }

    /// Behält die Reihenfolge der Ereignisse innerhalb eines Tages, neueste Tage zuerst.
    static func sections(of events: [SentryEvent], calendar: Calendar = .current) -> [SourceSection] {
        ClipSource.allCases.compactMap { source in
            let days = Dictionary(grouping: events.filter { $0.source == source }) {
                calendar.startOfDay(for: $0.timestamp)
            }
            guard !days.isEmpty else { return nil }
            return SourceSection(
                source: source,
                days: days.map { DaySection(day: $0.key, events: $0.value) }.sorted { $0.day > $1.day }
            )
        }
    }
}
