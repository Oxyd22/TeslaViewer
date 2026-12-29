import SwiftUI

/// Ein Ereignis mit Kopfzeile, Kameras und Steuerleiste. Je Ereignis neu erzeugen (`.id`).
struct EventDetailView: View {
    @State private var playback: PlaybackModel

    init(event: SentryEvent) {
        _playback = State(initialValue: PlaybackModel(event: event))
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top) { EventHeaderView(event: playback.event) }
            .safeAreaInset(edge: .bottom) {
                if playback.isReady {
                    // Die Leiste liegt auf Schwarz, im hellen Modus wäre ihre Schrift sonst unlesbar.
                    PlaybackBar(playback: playback).environment(\.colorScheme, .dark)
                }
            }
            .background(.black)
            .task { await playback.load() }
            .onDisappear { playback.tearDown() }
            .focusedSceneValue(playback)
    }

    @ViewBuilder
    private var content: some View {
        if playback.event.clips.isEmpty {
            ContentUnavailableView(
                "Keine Videodateien gefunden", systemImage: "exclamationmark.triangle",
                description: Text("Für dieses Ereignis wurden keine Kameraaufnahmen gefunden.")
            )
            .environment(\.colorScheme, .dark)
        } else {
            switch playback.phase {
            case .idle, .loading:
                ProgressView("Lade Videos…").environment(\.colorScheme, .dark)
            case .failed:
                ContentUnavailableView(
                    "Videos nicht lesbar", systemImage: "exclamationmark.triangle",
                    description: Text("Keine Aufnahme dieses Ereignisses lässt sich abspielen.")
                )
                .environment(\.colorScheme, .dark)
            case .ready:
                CameraGrid(playback: playback)
            }
        }
    }
}

private struct EventHeaderView: View {
    let event: SentryEvent

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.displayDate)
                    .font(.subheadline).fontWeight(.semibold)
                if let location = event.displayLocation {
                    Text(location).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Label(event.reason.display, systemImage: event.reason.systemIcon)
                .font(.caption)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(event.reason.severityColor.opacity(0.15), in: .rect(cornerRadius: 6))
                .foregroundStyle(event.reason.severityColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

#Preview {
    EventDetailView(event: .preview)
        .frame(width: 900, height: 550)
}
