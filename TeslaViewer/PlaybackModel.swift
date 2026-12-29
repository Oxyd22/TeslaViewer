import AVFoundation
import Observation

/// Spielt alle Kameras eines Ereignisses synchron auf einer gemeinsamen Zeitachse ab.
@Observable
final class PlaybackModel {
    enum Phase { case idle, loading, ready, failed }

    let event: SentryEvent
    var zoomedCamera: Camera?

    private(set) var phase = Phase.idle
    private(set) var players: [Camera: AVPlayer] = [:]
    private(set) var timeline = EventTimeline()
    private(set) var isPlaying = false
    private(set) var currentTime = 0.0

    var duration: Double { timeline.duration }
    var isReady: Bool { phase == .ready }

    private var ends: [Camera: Double] = [:]
    /// Die Kamera, deren Spur am längsten läuft. Nur sie erreicht sicher das Ende der Zeitachse.
    private var clockPlayer: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: (any NSObjectProtocol)?
    private var seekTask: Task<Void, Never>?
    private var isScrubbing = false
    /// Erhöht sich mit jedem Laden und Abbauen. Ein überholtes Laden darf nichts mehr veröffentlichen.
    private var generation = 0

    init(event: SentryEvent) {
        self.event = event
    }

    isolated deinit { tearDown() }

    // MARK: Laden

    func load() async {
        tearDown()
        let current = generation
        phase = .loading
        guard let composition = try? await EventComposition.make(for: event), isCurrent(current) else { return }

        var loaded = composition.items.mapValues { item in
            let player = AVPlayer(playerItem: item)
            player.automaticallyWaitsToMinimizeStalling = false  // Bedingung für setRate(_:time:atHostTime:)
            return player
        }
        // setRate(_:time:atHostTime:) löst vor readyToPlay eine nicht abfangbare NSException aus.
        while loaded.values.contains(where: \.isPreparing) {
            try? await Task.sleep(for: .milliseconds(20))
            guard isCurrent(current) else { return }
        }
        loaded = loaded.filter { $0.value.isPrepared }

        ends = composition.ends.filter { loaded[$0.key] != nil }
        guard let clock = Self.clockCamera(ends: ends), let clockPlayer = loaded[clock] else {
            phase = .failed
            return
        }
        players = loaded
        timeline = composition.timeline
        self.clockPlayer = clockPlayer
        observe(clockPlayer)
        phase = .ready
    }

    func tearDown() {
        generation += 1
        seekTask?.cancel()
        seekTask = nil
        if let timeObserver { clockPlayer?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        clockPlayer = nil
        players.values.forEach { $0.pause() }
        players = [:]
        ends = [:]
        timeline = EventTimeline()
        currentTime = 0
        isPlaying = false
        isScrubbing = false
        phase = .idle
    }

    /// Bei Gleichstand entscheidet die Reihenfolge in `Camera`, also zuerst Front.
    static func clockCamera(ends: [Camera: Double]) -> Camera? {
        let latest = ends.values.max()
        return Camera.allCases.first { ends[$0] != nil && ends[$0] == latest }
    }

    private func isCurrent(_ value: Int) -> Bool { value == generation && !Task.isCancelled }

    private func observe(_ player: AVPlayer) {
        timeObserver = player.addPeriodicTimeObserver(forInterval: .seconds(0.25), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                // Während einer Suche meldet der Player noch alte Zeiten.
                guard let self, self.seekTask == nil, !self.isScrubbing, time.isNumeric else { return }
                self.currentTime = min(max(0, time.seconds), self.duration)
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // Beim Ziehen entscheidet erst das Loslassen, ob die Wiedergabe endet.
                guard let self, self.seekTask == nil, !self.isScrubbing else { return }
                self.pause()
                self.currentTime = self.duration
            }
        }
    }

    // MARK: Steuerung

    func togglePlayback() {
        guard isReady else { return }
        if isPlaying {
            pause()
        } else {
            isPlaying = true
            if isAtEnd {
                seek(to: 0)
            } else if seekTask == nil {
                startPlayers()
            }  // sonst startet die laufende Suche nach ihrem Abschluss
        }
    }

    func seek(to time: Double) {
        isScrubbing = false
        seekPlayers(to: time, tolerance: .zero)
    }

    /// Ungenaue, dafür flüssige Suche beim Ziehen. Muss mit `seek(to:)` enden.
    func scrub(to time: Double) {
        isScrubbing = true
        seekPlayers(to: time, tolerance: .seconds(0.25))
    }

    func step(by seconds: Double) { seek(to: currentTime + seconds) }

    func jumpToTrigger() {
        if let trigger = timeline.triggerOffset { seek(to: trigger) }
    }

    private var isAtEnd: Bool { currentTime >= duration - 0.05 }

    private func pause() {
        isPlaying = false
        players.values.forEach { $0.pause() }
    }

    private func seekPlayers(to time: Double, tolerance: CMTime) {
        guard isReady else { return }
        currentTime = max(0, min(time, duration))
        let target = CMTime.seconds(currentTime)
        let players = Array(players.values)
        seekTask?.cancel()
        seekTask = Task {
            guard !Task.isCancelled else { return }
            await withTaskGroup { group in
                for player in players {
                    group.addTask {
                        _ = await player.seek(to: target, toleranceBefore: tolerance, toleranceAfter: tolerance)
                    }
                }
            }
            guard !Task.isCancelled else { return }
            seekTask = nil
            guard isPlaying, !isScrubbing else { return }
            if isAtEnd { pause() } else { startPlayers() }
        }
    }

    /// Startet alle Kameras zum selben Host-Zeitpunkt, sonst laufen sie sichtbar auseinander.
    private func startPlayers() {
        guard let clockPlayer else { return }
        let time = clockPlayer.currentTime()
        let hostTime = CMClock.hostTimeClock.time + .seconds(0.15)
        for (camera, player) in players where ends[camera, default: 0] > time.seconds {
            player.setRate(1, time: time, atHostTime: hostTime)
        }
    }
}

private extension AVPlayer {
    var isPreparing: Bool {
        guard status != .failed, let item = currentItem, item.status != .failed else { return false }
        return status == .unknown || item.status == .unknown
    }

    var isPrepared: Bool { status == .readyToPlay && currentItem?.status == .readyToPlay }
}
