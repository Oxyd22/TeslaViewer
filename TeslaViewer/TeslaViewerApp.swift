import SwiftUI

@main
struct TeslaViewerApp: App {
    var body: some Scene {
        WindowGroup("Dashcam Grid Viewer") {
            ContentView()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            FileCommands()
            PlaybackCommands()
        }
    }
}

/// Menübefehle wirken auf die Modelle des aktiven Fensters und sind ohne passendes Modell gesperrt.
private struct FileCommands: Commands {
    @FocusedValue(EventLibrary.self) private var library

    var body: some Commands {
        CommandGroup(replacing: .help) {}
        CommandGroup(after: .newItem) {
            Divider()
            Button("Ordner öffnen…") { library?.chooseFolder() }
                .keyboardShortcut("o")
                .disabled(library == nil)
            Button("Im Finder zeigen") { library?.selectedEvent?.revealInFinder() }
                .keyboardShortcut("r")
                .disabled(library?.selectedEvent == nil)
        }
    }
}

private struct PlaybackCommands: Commands {
    @FocusedValue(PlaybackModel.self) private var playback

    var body: some Commands {
        CommandMenu("Wiedergabe") {
            Group {
                Button("Abspielen/Pause") { playback?.togglePlayback() }
                    .keyboardShortcut(.space, modifiers: [])
                Divider()
                Button("1 Sekunde zurück") { playback?.step(by: -1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("1 Sekunde vor") { playback?.step(by: 1) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("Zum Ereignis springen") { playback?.jumpToTrigger() }
                    .keyboardShortcut(.return)
                    .disabled(playback?.timeline.triggerOffset == nil)
            }
            .disabled(playback?.isReady != true)
            Divider()
            Button("Kamera-Fokus beenden") { playback?.zoomedCamera = nil }
                .keyboardShortcut(.escape, modifiers: [])
                .disabled(playback?.zoomedCamera == nil)
        }
    }
}
