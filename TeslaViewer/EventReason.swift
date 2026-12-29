import SwiftUI

/// Auslöser aus dem Feld `reason` der event.json.
nonisolated enum EventReason: Hashable, Sendable {
    case objectDetected
    case objectNearVehicle
    case personDetected
    case handlePulled
    case collision
    case acceleration(magnitude: Double?)
    case honk
    case manuallySaved
    case generic
    case unknown(String)

    init(raw: String?) {
        guard let raw, !raw.isEmpty else {
            self = .generic
            return
        }
        switch raw {
        case "sentry_aware_object_detection":
            self = .objectDetected
        case "sentry_aware_acc_object_detection":
            self = .objectNearVehicle
        case "sentry_aware_body_cam_object_detection":
            self = .personDetected
        case "sentry_locked_handle_pulled":
            self = .handlePulled
        case "sentry_aware_collision":
            self = .collision
        case "user_interaction_honk":
            self = .honk
        case "user_interaction_dashcam_icon_tapped",
             "user_interaction_dashcam_panel_save",
             "user_interaction_dashcam_multifunction_selected",
             "user_interaction_dashcam_launcher_action_tapped":
            self = .manuallySaved
        default:
            let accelPrefix = "sentry_aware_accel_"
            if raw.hasPrefix(accelPrefix) {
                self = .acceleration(magnitude: Double(raw.dropFirst(accelPrefix.count)))
            } else {
                self = .unknown(raw)
            }
        }
    }

    var display: String {
        switch self {
        case .objectDetected: "Objekt erkannt"
        case .objectNearVehicle: "Objekt nahe Fahrzeug"
        case .personDetected: "Person erkannt"
        case .handlePulled: "Türgriff gezogen"
        case .collision: "Kollision"
        case .acceleration: "Erschütterung"
        case .honk: "Hupe betätigt"
        case .manuallySaved: "Manuell gespeichert"
        case .generic: "Sentry-Ereignis"
        case .unknown(let raw): raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    var systemIcon: String {
        switch self {
        case .objectDetected, .objectNearVehicle: "eye.fill"
        case .personDetected: "figure.walk"
        case .handlePulled: "hand.raised.fill"
        case .collision: "exclamationmark.triangle.fill"
        case .acceleration: "waveform.path.ecg"
        case .honk: "speaker.wave.2.fill"
        case .manuallySaved: "square.and.arrow.down"
        case .generic, .unknown: "video.fill"
        }
    }

    var severityColor: Color {
        switch self {
        case .collision: .red
        case .objectDetected, .objectNearVehicle, .personDetected, .handlePulled, .acceleration: .orange
        case .honk, .manuallySaved, .generic, .unknown: .accentColor
        }
    }
}
