import Foundation

/// Liest TeslaCam-Ordner. Erlaubt sind die TeslaCam-Wurzel, SentryClips, SavedClips, ein Ordner mit
/// Ereignisordnern oder ein einzelner Ereignisordner.
nonisolated enum EventLoader {
    struct ScanResult: Equatable, Sendable {
        /// Neueste zuerst.
        var events: [SentryEvent] = []
        /// EncryptedClips war vorhanden und wurde übersprungen.
        var skippedEncrypted = false
        /// Der Ordner fehlt oder ist nicht lesbar, im Unterschied zu einem Ordner ohne Ereignisse.
        var isUnreadable = false
    }

    /// Bei Abbruch ist das Ergebnis unvollständig, der Aufrufer muss es verwerfen.
    @concurrent
    static func scan(root: URL, timeZone: TimeZone = .current) async -> ScanResult {
        guard let children = subfolders(of: root) else { return ScanResult(isUnreadable: true) }

        if let date = parseTimestamp(root.lastPathComponent, timeZone: timeZone) {
            let parent = root.deletingLastPathComponent().lastPathComponent
            let source: ClipSource = parent == ClipSource.saved.folderName ? .saved : .sentry
            return ScanResult(events: [event(at: root, timestamp: date, source: source, timeZone: timeZone)])
        }

        var folders: [(url: URL, source: ClipSource)] = []
        var isUnreadable = false
        if let source = ClipSource.allCases.first(where: { $0.folderName == root.lastPathComponent }) {
            folders = children.map { ($0, source) }
        } else {
            let sources = ClipSource.allCases.filter { source in
                children.contains { $0.lastPathComponent == source.folderName }
            }
            for source in sources {
                if let found = subfolders(of: root.appending(path: source.folderName)) {
                    folders += found.map { ($0, source) }
                } else {
                    isUnreadable = true
                }
            }
            if sources.isEmpty { folders = children.map { ($0, .sentry) } }
        }

        var events: [SentryEvent] = []
        for folder in folders {
            if Task.isCancelled { break }
            guard let date = parseTimestamp(folder.url.lastPathComponent, timeZone: timeZone) else { continue }
            events.append(event(at: folder.url, timestamp: date, source: folder.source, timeZone: timeZone))
        }
        events.sort {
            ($0.timestamp, $0.folderURL.lastPathComponent) > ($1.timestamp, $1.folderURL.lastPathComponent)
        }
        return ScanResult(
            events: events,
            skippedEncrypted: children.contains { $0.lastPathComponent == "EncryptedClips" },
            isUnreadable: isUnreadable && events.isEmpty
        )
    }

    /// Liest `YYYY-MM-DD_HH-mm-ss` (Ordner, Dateien) und `YYYY-MM-DDTHH:mm:ss` (event.json) am Textanfang.
    /// Text dahinter ist erlaubt, damit umbenannte Ordner wie „… Parkhaus“ lesbar bleiben.
    static func parseTimestamp(_ text: String, timeZone: TimeZone) -> Date? {
        let pattern = /(\d{4})-(\d{2})-(\d{2})[_T](\d{2})[-:](\d{2})[-:](\d{2})/
        guard let match = text.prefixMatch(of: pattern)?.output,
              let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
              let hour = Int(match.4), let minute = Int(match.5), let second = Int(match.6),
              1...12 ~= month, hour < 24, minute < 60, second < 60
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // Kein isValidDate: Uhrzeiten in der Lücke der Zeitumstellung kommen vor, wenn das Auto in einer
        // anderen Zeitzone aufgenommen hat.
        guard let date = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )), calendar.component(.day, from: date) == day else { return nil }
        return date
    }

    private static func subfolders(of folder: URL) -> [URL]? {
        try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        ).filter(\.hasDirectoryPath)
    }

    private static func event(
        at folder: URL, timestamp: Date, source: ClipSource, timeZone: TimeZone
    ) -> SentryEvent {
        let metadata = (try? Data(contentsOf: folder.appending(path: "event.json")))
            .flatMap { try? JSONDecoder().decode(Metadata.self, from: $0) }
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        return SentryEvent(
            folderURL: folder,
            timestamp: timestamp,
            triggerTimestamp: metadata?.timestamp.flatMap { parseTimestamp($0, timeZone: timeZone) },
            city: metadata?.city,
            street: metadata?.street,
            reason: EventReason(raw: metadata?.reason),
            thumbnailURL: files.first { $0.lastPathComponent == "thumb.png" },
            source: source,
            clips: clips(from: files, timeZone: timeZone)
        )
    }

    /// Dateiname: 19 Zeichen Zeitstempel, „-“, Kamera. Andere MP4s, etwa Kopien, werden übergangen.
    private static func clips(from files: [URL], timeZone: TimeZone) -> [SentryClip] {
        var groups: [Substring: [Camera: URL]] = [:]
        for file in files where file.pathExtension.lowercased() == "mp4" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard let camera = Camera(rawValue: String(stem.dropFirst(20))) else { continue }
            groups[stem.prefix(19), default: [:]][camera] = file
        }
        return groups.compactMap { stamp, urls in
            parseTimestamp(String(stamp), timeZone: timeZone).map { SentryClip(timestamp: $0, cameraURLs: urls) }
        }.sorted { $0.timestamp < $1.timestamp }
    }
}

/// Jedes Feld einzeln lesen: Ein unerwarteter Typ darf nicht alle Angaben verwerfen.
private nonisolated struct Metadata: Decodable {
    let timestamp, city, street, reason: String?

    private enum CodingKeys: CodingKey { case timestamp, city, street, reason }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? {
            guard let value = try? container.decode(String.self, forKey: key) else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        timestamp = text(.timestamp)
        city = text(.city)
        street = text(.street)
        reason = text(.reason)
    }
}
