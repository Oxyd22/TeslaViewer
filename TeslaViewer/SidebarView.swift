import SwiftUI

struct SidebarView: View {
    @Bindable var library: EventLibrary

    var body: some View {
        switch library.phase {
        case .loading:
            ProgressView("Lade Ereignisse…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .noFolder:
            ContentUnavailableView(
                "Kein Ordner geladen", systemImage: "car.fill",
                description: Text("Öffne einen Dashcam-Ordner, um Ereignisse zu sehen.")
            )
        case .unreadable:
            ContentUnavailableView(
                "Ordner nicht erreichbar", systemImage: "externaldrive.badge.questionmark",
                description: Text("Prüfe, ob das Laufwerk angeschlossen ist, und öffne den Ordner erneut.")
            )
        case .loaded where library.sections.isEmpty:
            ContentUnavailableView(
                "Keine Ereignisse gefunden", systemImage: "questionmark.folder.fill",
                description: library.skippedEncrypted ? Text(Self.encryptedHint) : nil
            )
        case .loaded:
            list
        }
    }

    private static let encryptedHint = "Verschlüsselte Clips werden übersprungen."

    private var list: some View {
        List(selection: $library.selection) {
            ForEach(library.sections) { section in
                Section(section.source.displayName) {
                    ForEach(section.days) { day in
                        Text(day.day, format: .dateTime.day().month(.wide).year())
                            .font(.caption).fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                        ForEach(day.events) { event in
                            EventRowView(event: event)
                                .accessibilityIdentifier("event.\(event.folderURL.lastPathComponent)")
                        }
                    }
                }
            }
            if library.skippedEncrypted {
                Text(Self.encryptedHint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.sidebar)
    }
}

struct EventRowView: View {
    let event: SentryEvent
    @State private var thumbnail: CGImage?

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 5)
                .fill(.secondary.opacity(0.2))
                .frame(width: 62, height: 40)
                .overlay {
                    if let thumbnail {
                        Image(decorative: thumbnail, scale: 1).resizable().scaledToFill()
                    } else {
                        Image(systemName: "video").foregroundStyle(.secondary)
                    }
                }
                .clipShape(.rect(cornerRadius: 5))
                .task(id: event.thumbnailURL) {
                    guard let url = event.thumbnailURL else { return }
                    thumbnail = await Self.loadThumbnail(url)
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(event.displayTime)
                    .font(.caption).fontWeight(.semibold)
                if let city = event.city {
                    Text(city).font(.caption2).foregroundStyle(.secondary)
                }
                Label(event.reason.display, systemImage: event.reason.systemIcon)
                    .font(.caption2)
                    .foregroundStyle(event.reason.severityColor)
                Text("\(event.clips.count) Clip\(event.clips.count == 1 ? "" : "s")")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    @concurrent
    private nonisolated static func loadThumbnail(_ url: URL) async -> CGImage? {
        guard !Task.isCancelled, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 160,
        ] as CFDictionary)
    }
}

#Preview {
    EventRowView(event: .preview)
        .frame(width: 260)
        .padding()
}
