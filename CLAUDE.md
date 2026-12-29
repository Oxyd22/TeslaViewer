# CLAUDE.md

macOS app for Tesla Dashcam and Sentry Mode recordings. It reads a TeslaCam folder and plays all six cameras in sync in a 3×2 grid.

The visible product is "Dashcam Grid Viewer" (`PRODUCT_NAME`, window title); target and module stay `TeslaViewer`. The build yields `Dashcam Grid Viewer.app`. The untracked `TeslaViewer.app` in the repo root is not the build output.

## Build and test

Use the Xcode MCP tools: open `TeslaViewer.xcodeproj` with `XcodeOpenWorkspace`, then pass its `workspaceIdentifier` to `BuildProject`, `RunAllTests`, `RunSomeTests` (`targetName: "TeslaViewerTests"`) or `XcodeRefreshCodeIssuesInFile`.

- Deployment target macOS 27.0, so Liquid Glass APIs need no availability checks.
- App target: Swift 6, default isolation `MainActor`. Background work is marked `nonisolated`/`@concurrent`, as in `EventLoader.scan`. Test targets: Swift 5 without that default, hence `@Test @MainActor` for `VideoPlayerManager`.
- Unit tests: Swift Testing in `TeslaViewerTests/TeslaViewerTests.swift`. UI tests: XCUITest.

## Architecture

Sources are in `TeslaViewer/`.

| File | Content |
|------|---------|
| `Models.swift` | `EventReason`, `SentryClip`, `SentryEvent`, `ClipSource`, preview data (`SentryEvent.preview`, `.previewList`) |
| `FolderStore.swift` | Folder picker and security-scoped bookmark |
| `EventLoader.swift` | File system scan and parsing |
| `EventComposition.swift` | Joins all clips of an event into one composition per camera |
| `VideoPlayerManager.swift` | `@MainActor @Observable`, all players and the shared timeline |
| `VideoGridView.swift` | Grid, `CameraCell`, `PlayerView`; publishes `PlaybackActions` as focused value |
| `ContentView.swift` | Sidebar, event rows, placeholder |
| `TeslaViewerApp.swift` | Window setup and all menu commands |

- **Scan:** `EventLoader.scan(root:)` accepts a TeslaCam root (SentryClips and/or SavedClips), one of those folders, a folder that directly contains event folders, or a single event folder. EncryptedClips is skipped and reported in `ScanResult.skippedEncrypted`.
- **Playback:** one `AVPlayer` per camera covers the whole event on one continuous timeline. There is no clip navigation; clips only show as tick marks (`clipBoundaries`). The time observer runs on `front`, or the first available camera.
- **`PlayerView`** wraps a plain `AVPlayerLayer`. `AVPlayerView` was too heavy with six tiles.
- **Keyboard shortcuts** are menu commands in `TeslaViewerApp` that act through `PlaybackActions`, not key handlers in the grid. Open folder (Cmd+O) uses its own focused value, `openFolderAction` from `ContentView`.
- **Sandbox:** user-selected files are read-only and only reachable through the `FolderStore` bookmark. The app writes nothing into the TeslaCam folder.

## Tesla file format

Event folders are named `YYYY-MM-DD_HH-mm-ss` and hold an `event.json` plus files named `YYYY-MM-DD_HH-mm-ss-<camera>.mp4`. The timestamp prefix is always 19 characters, followed by `-` and the camera key: `front`, `back`, `left_repeater`, `right_repeater`, `left_pillar`, `right_pillar`.

## Conventions

- UI strings and code comments are German.
- State uses `@Observable` and async/await, no Combine.
