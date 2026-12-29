import Foundation

/// Startargumente für Tests. In Release-Builds wirkungslos.
enum LaunchOptions {
    #if DEBUG
    /// `-uiTestFixture <Fall aus DebugFixture>`: öffnet einen erzeugten Ordner statt des gemerkten.
    static var fixture: DebugFixture? {
        UserDefaults.standard.string(forKey: "uiTestFixture").flatMap(DebugFixture.init)
    }

    /// Die App ist nur Host der Unit-Tests und darf den echten Ordner des Nutzers nicht laden.
    static var isUnitTestHost: Bool {
        ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
    }
    #endif
}

extension EventLibrary {
    func start() async {
        #if DEBUG
        if LaunchOptions.isUnitTestHost { return }
        if let fixture = LaunchOptions.fixture {
            if let url = try? await fixture.write() { await load(url) }
            return
        }
        #endif
        await restore()
    }
}
