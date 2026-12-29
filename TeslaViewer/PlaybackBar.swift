import SwiftUI

/// Eigene View, damit die Zeitanzeige nur diese Leiste neu zeichnet und nicht das Kameraraster.
struct PlaybackBar: View {
    let playback: PlaybackModel

    var body: some View {
        GlassEffectContainer {
            HStack(spacing: 14) {
                Button(action: playback.togglePlayback) {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 18)
                }
                .accessibilityLabel(playback.isPlaying ? "Pause" : "Abspielen")
                .accessibilityIdentifier("playback.toggle")

                Text(playback.currentTime.clockText)
                    .font(.caption.monospacedDigit())
                    .frame(width: 42, alignment: .trailing)
                    .accessibilityIdentifier("playback.currentTime")

                TimelineBar(playback: playback)

                Text(playback.duration.clockText)
                    .font(.caption.monospacedDigit())
                    .frame(width: 42)
                    .accessibilityIdentifier("playback.duration")

                if playback.timeline.triggerOffset != nil {
                    Button(action: playback.jumpToTrigger) { Image(systemName: "bolt.fill") }
                        .help("Zum Ereignis springen")
                        .accessibilityLabel("Zum Ereignis springen")
                        .accessibilityIdentifier("playback.jumpToTrigger")
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 20))
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }
}

/// Zeitleiste mit Strichen an den Clipgrenzen und einer Marke am Auslöser.
private struct TimelineBar: View {
    let playback: PlaybackModel

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25)).frame(height: 4)
                Capsule().fill(.white).frame(width: x(playback.currentTime, width), height: 4)

                ForEach(playback.timeline.clipBoundaries, id: \.self) { boundary in
                    Rectangle()
                        .fill(.white.opacity(0.5))
                        .frame(width: 1, height: 8)
                        .offset(x: x(boundary, width))
                }

                if let trigger = playback.timeline.triggerOffset {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(playback.event.reason.severityColor)
                        .offset(x: x(trigger, width) - 4, y: -10)
                }

                Circle()
                    .fill(.white)
                    .frame(width: 12, height: 12)
                    .offset(x: x(playback.currentTime, width) - 6)
            }
            .frame(height: 20)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { playback.scrub(to: time($0.location.x, width)) }
                    .onEnded { playback.seek(to: time($0.location.x, width)) }
            )
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Zeitleiste")
        .accessibilityValue(playback.currentTime.clockText)
        .accessibilityIdentifier("playback.timeline")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: playback.step(by: 5)
            case .decrement: playback.step(by: -5)
            @unknown default: break
            }
        }
    }

    private func x(_ time: Double, _ width: Double) -> Double {
        playback.duration > 0 ? time / playback.duration * width : 0
    }

    private func time(_ x: Double, _ width: Double) -> Double {
        width > 0 ? x / width * playback.duration : 0
    }
}
