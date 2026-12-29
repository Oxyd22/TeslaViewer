import SwiftUI

struct ContentView: View {
    @State private var library = EventLibrary()

    var body: some View {
        NavigationSplitView {
            SidebarView(library: library)
                .frame(minWidth: 260)
        } detail: {
            if let event = library.selectedEvent {
                EventDetailView(event: event)
                    .id(event.id)
            } else {
                PlaceholderView(hasEvents: !library.sections.isEmpty)
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Ordner öffnen", systemImage: "folder.badge.plus", action: library.chooseFolder)
                    .accessibilityIdentifier("toolbar.openFolder")
            }
            ToolbarItem {
                Button("Im Finder zeigen", systemImage: "folder") { library.selectedEvent?.revealInFinder() }
                    .disabled(library.selectedEvent == nil)
                    .accessibilityIdentifier("toolbar.reveal")
            }
        }
        .task { await library.start() }
        .focusedSceneValue(library)
    }
}

extension EventLibrary {
    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Dashcam-Ordner oder SentryClips-Ordner auswählen"
        panel.prompt = "Öffnen"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await open(url) }
    }
}

extension SentryEvent {
    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([folderURL])
    }
}

struct PlaceholderView: View {
    let hasEvents: Bool

    var body: some View {
        ContentUnavailableView(
            hasEvents ? "Ereignis aus der Liste wählen" : "Dashcam-Ordner öffnen",
            systemImage: hasEvents ? "car.rear.fill" : "folder.badge.plus"
        )
    }
}

#Preview {
    PlaceholderView(hasEvents: false)
        .frame(width: 500, height: 400)
}
