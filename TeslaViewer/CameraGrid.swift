import AVFoundation
import SwiftUI

/// Alle Kameras im Raster oder eine vergrößerte Kamera.
struct CameraGrid: View {
    let playback: PlaybackModel
    @Namespace private var namespace

    var body: some View {
        Group {
            if let camera = playback.zoomedCamera {
                tile(camera, hint: "Zurück zur Rasteransicht") { playback.zoomedCamera = nil }
                    // Das Menükürzel allein erhält Esc nicht zuverlässig.
                    .keyboardShortcut(.cancelAction)
            } else {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    ForEach(Camera.grid, id: \.self) { row in
                        GridRow {
                            ForEach(row, id: \.self) { camera in
                                tile(camera, hint: "Kamera vergrößern") { playback.zoomedCamera = camera }
                            }
                        }
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playback.zoomedCamera)
    }

    private func tile(_ camera: Camera, hint: String, action: @escaping () -> Void) -> some View {
        let player = playback.players[camera]
        return Button(action: action) {
            CameraTile(player: player, label: camera.label)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .matchedGeometryEffect(id: camera, in: namespace)
        .accessibilityLabel(camera.label)
        .accessibilityValue(player == nil ? CameraTile.noSignal : "")
        .accessibilityHint(hint)
        .accessibilityIdentifier("camera.\(camera.rawValue)")
    }
}

private struct CameraTile: View {
    static let noSignal = "Kein Signal"

    let player: AVPlayer?
    let label: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let player {
                PlayerView(player: player)
            } else {
                Color.black.overlay {
                    VStack(spacing: 4) {
                        Image(systemName: "video.slash.fill")
                        Text(Self.noSignal).font(.caption2)
                    }
                    .foregroundStyle(.gray.opacity(0.6))
                }
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.black.opacity(0.55), in: .rect(cornerRadius: 3))
                .padding(5)
        }
    }
}

/// Reine `AVPlayerLayer`: `AVPlayerView` ist bei sechs Kacheln zu schwer.
private struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        let view = ClickThroughView()
        view.layer = layer  // vor wantsLayer, damit die View die eigene Ebene behält
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }

    /// Klicks gehören dem SwiftUI-Button um die Kachel.
    private final class ClickThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
