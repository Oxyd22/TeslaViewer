import XCTest

/// Startet die App mit einem erzeugten Ordner (`DebugFixture`), nie mit dem Ordner des Nutzers.
@MainActor
final class TeslaViewerUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        app.terminate()
    }

    private func launch(_ fixture: String) {
        app.launchArguments = ["-uiTestFixture", fixture, "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func text(_ value: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", value, value)).firstMatch
    }

    private func expectTime(_ time: String, line: UInt = #line) {
        let current = element("playback.currentTime")
        let matches = NSPredicate { _, _ in
            MainActor.assumeIsolated { current.value as? String == time || current.label == time }
        }
        wait(for: [expectation(for: matches, evaluatedWith: nil)], timeout: 5)
    }

    func testOpensNewestEventWithAllCameras() {
        launch("standard")
        XCTAssertTrue(element("playback.toggle").waitForExistence(timeout: 20))
        for camera in ["front", "back", "left_pillar", "right_pillar", "left_repeater", "right_repeater"] {
            XCTAssertTrue(element("camera.\(camera)").exists, camera)
        }
        XCTAssertTrue(text("Unter den Linden, Berlin").exists)
        XCTAssertTrue(text("00:08").exists)
        expectTime("00:00")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Raster"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testPlaybackControlsAndShortcuts() {
        launch("standard")
        let toggle = element("playback.toggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))

        app.typeKey(.return, modifierFlags: .command)
        expectTime("00:06")
        app.typeKey(.leftArrow, modifierFlags: [])
        expectTime("00:05")
        app.typeKey(.rightArrow, modifierFlags: [])
        expectTime("00:06")

        app.typeKey(.space, modifierFlags: [])
        expectTime("00:08")
        XCTAssertEqual(toggle.label, "Abspielen")
        toggle.click()
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Pause", timeout: 2))
        toggle.click()
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Abspielen", timeout: 2))

        element("playback.jumpToTrigger").click()
        expectTime("00:06")
        element("playback.timeline").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        expectTime("00:02")
    }

    func testCameraZoomAndEscape() {
        launch("standard")
        let back = element("camera.back")
        XCTAssertTrue(back.waitForExistence(timeout: 20))
        for _ in 1...3 {
            back.click()
            XCTAssertTrue(element("camera.front").waitForNonExistence(timeout: 3))
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(element("camera.front").waitForExistence(timeout: 3))
        }
        back.click()
        XCTAssertTrue(element("camera.front").waitForNonExistence(timeout: 3))
        back.click()
        XCTAssertTrue(element("camera.front").waitForExistence(timeout: 3))
    }

    func testSelectingAnotherEvent() {
        launch("standard")
        let saved = element("event.2025-12-22_08-30-00")
        XCTAssertTrue(saved.waitForExistence(timeout: 20))
        saved.click()
        XCTAssertTrue(text("00:02").waitForExistence(timeout: 10))
        XCTAssertFalse(element("playback.jumpToTrigger").exists)
        XCTAssertEqual(element("camera.front").value as? String, "Kein Signal")
        XCTAssertNotEqual(element("camera.back").value as? String, "Kein Signal")
    }

    /// Leertaste und Pfeile sind Menükürzel ohne Zusatztaste. Sie müssen auch bei Fokus in der Liste wirken.
    func testShortcutsWorkWhileSidebarHasFocus() {
        launch("standard")
        let row = element("event.2025-12-23_12-00-00")
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(element("playback.toggle").waitForExistence(timeout: 20))
        row.click()
        app.typeKey(.rightArrow, modifierFlags: [])
        expectTime("00:01")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(text("Hamburg").waitForExistence(timeout: 5))
        XCTAssertTrue(text("00:02").waitForExistence(timeout: 10))
    }

    func testEmptyEncryptedAndBrokenFolders() {
        launch("empty")
        XCTAssertTrue(text("Keine Ereignisse gefunden").waitForExistence(timeout: 10))
        XCTAssertFalse(element("toolbar.reveal").isEnabled)
        app.terminate()

        launch("encrypted")
        XCTAssertTrue(text("Verschlüsselte Clips werden übersprungen.").waitForExistence(timeout: 10))
        app.terminate()

        launch("broken")
        XCTAssertTrue(text("Videos nicht lesbar").waitForExistence(timeout: 10))
        XCTAssertFalse(element("playback.toggle").exists)
    }
}
