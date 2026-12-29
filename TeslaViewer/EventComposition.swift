import AVFoundation

/// Eine durchgehende Spur je Kamera über alle Clips eines Ereignisses.
struct EventComposition {
    let timeline: EventTimeline
    let items: [Camera: AVPlayerItem]
    /// Ende des letzten Bildes je Kamera. Fehlt eine Kamera am Schluss, liegt es vor `timeline.duration`.
    let ends: [Camera: Double]

    /// Kameras ohne lesbares Video kommen nicht vor. Fehlt eine Kamera in einem früheren Clip, bleibt
    /// ihre Spur dort leer, alle Kameras behalten dieselbe Zeitachse.
    static func make(for event: SentryEvent) async throws(CancellationError) -> EventComposition {
        var sources: [[Camera: Source]] = []
        for clip in event.clips {
            sources.append(await loadSources(of: clip))
            if Task.isCancelled { throw CancellationError() }
        }

        let durations = sources.map { $0.values.map(\.duration).max() ?? 0 }
        let timeline = EventTimeline(
            clips: zip(event.clips, durations).map { ($0.timestamp, $1) }, trigger: event.triggerTimestamp
        )

        var items: [Camera: AVPlayerItem] = [:]
        var ends: [Camera: Double] = [:]
        for camera in Camera.allCases {
            let composition = AVMutableComposition()
            guard let track = composition.addMutableTrack(
                withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { continue }
            for segment in timeline.segments {
                // Die Spuren sind schon geladen; AVAssetTrack selbst darf nicht aus einem Task heraus.
                guard let source = sources[segment.clipIndex][camera],
                      let video = try? await source.asset.loadTracks(withMediaType: .video).first
                else { continue }
                // insertTimeRange begrenzt nicht auf die Quelle, deshalb deren eigene Dauer nehmen.
                let range = CMTimeRange(start: .zero, duration: .seconds(source.duration))
                guard (try? track.insertTimeRange(range, of: video, at: .seconds(segment.start))) != nil
                else { continue }
                ends[camera] = segment.start + source.duration
            }
            if ends[camera] != nil { items[camera] = AVPlayerItem(asset: composition) }
        }
        return EventComposition(timeline: timeline, items: items, ends: ends)
    }

    private nonisolated struct Source: Sendable {
        let asset: AVURLAsset
        let duration: Double
    }

    /// Lädt die höchstens sechs Dateien eines Clips gleichzeitig, mehr würde ein USB-Laufwerk ausbremsen.
    private static func loadSources(of clip: SentryClip) async -> [Camera: Source] {
        await withTaskGroup(of: (Camera, Source?).self) { group in
            for (camera, url) in clip.cameraURLs {
                group.addTask { (camera, await loadSource(url)) }
            }
            var sources: [Camera: Source] = [:]
            for await (camera, source) in group { sources[camera] = source }
            return sources
        }
    }

    @concurrent
    private nonisolated static func loadSource(_ url: URL) async -> Source? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let range = try? await track.load(.timeRange)
        else { return nil }
        let duration = EventTimeline.snapped(range.end.seconds)
        return duration > 0 ? Source(asset: asset, duration: duration) : nil
    }
}

nonisolated extension CMTime {
    static func seconds(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: EventTimeline.timescale)
    }
}
