# CLAUDE.md

macOS app for Tesla Dashcam and Sentry Mode recordings. It reads a TeslaCam folder and plays all six cameras in sync in a 3×2 grid.

The visible product is "Dashcam Grid Viewer" (`PRODUCT_NAME`, window title); target and module stay `TeslaViewer`. The untracked `TeslaViewer.app` in the repo root is not the build output. The GitHub repo is public.

## Build and test

| Command | Runs |
|---|---|
| `scripts/test.sh` | build and unit tests, about 5 s of tests |
| `scripts/test.sh ui` | UI tests, about 1 min; they take over mouse and keyboard |
| `scripts/test.sh all` | both, one after the other |
| `scripts/test.sh release` | Release build only; run it after touching `#if DEBUG` or previews |
| `scripts/test.sh coverage` | unit tests with line coverage per file |

The script prints only warnings, errors and results; full logs are in `build/logs`. The Xcode MCP tools work too (`XcodeOpenWorkspace`, then `BuildProject`, `RunSomeTests`, `RenderPreview`).

- A UI test can fail because someone used the computer. Check the screen recording in `build/logs/ui.xcresult` (`xcrun xcresulttool export attachments`) before changing code.
- UI tests start the app with `-uiTestFixture <case>`. `DebugFixture` then generates a folder with real short videos. As the unit test host, the app loads no folder. Tests must never open the user's saved folder.
- Tests do not cover the open panel, restoring the sandbox bookmark, HEVC or real Tesla recordings. After changes there, check a Release build by hand.
- New files need no project entry, the folders are synchronized. Project settings are in `project.xcproj` (JSON), there is no `project.pbxproj`.

## Architecture

`EventLoader.scan` → `EventLibrary` (folder, selection; one per window) → `SentryEvent` → `PlaybackModel` (one per opened event) → views. Models hold the logic and are unit tested, views only display. Menu commands in `TeslaViewerApp` reach the models of the active window through `focusedSceneValue`.

Rules that are easy to break:

- **Start only when ready.** `setRate(_:time:atHostTime:)` throws an uncatchable NSException before `readyToPlay`. `PlaybackModel.phase` becomes `.ready` only after every player is ready or has failed.
- **One timeline for all cameras.** A clip is as long as its longest readable camera file. A camera that is missing or shorter leaves a gap in its own track and never shifts the others.
- **Clock player.** Time and end are observed on the camera whose track ends last, not always `front`.
- **Trigger time.** Recording gaps between clips do not exist on the timeline. Convert wall-clock times only with `EventTimeline`.
- **Overtaken work.** `load` and seeks can be overtaken by newer ones. Check `isCurrent` or cancellation after every `await` before changing state.
- **Escape** needs `.keyboardShortcut(.cancelAction)` on the zoomed tile; the menu shortcut alone does not receive it reliably.
- **Sandbox.** Folders are read-only and reachable only while `FolderStore` holds the security scope. The app writes nothing into them.

## Tesla file format

Event folders are named `YYYY-MM-DD_HH-mm-ss` and hold an optional `event.json`, `thumb.png` and files named `YYYY-MM-DD_HH-mm-ss-<camera>.mp4`. Camera keys are the raw values of `Camera`. `event.json` has `timestamp` (trigger, `YYYY-MM-DDTHH:mm:ss`, no time zone), `city`, `street`, `reason`. EncryptedClips cannot be played; it is skipped and reported.

## Conventions

- UI strings and code comments are German. Comments only say why.
- One topic per file, `@Observable` and async/await, no Combine. Default isolation is `MainActor` in the app target only; background work is `nonisolated` and `@concurrent`.
- Every bug fix comes with a test that fails without it.
