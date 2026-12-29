import Testing
@testable import TeslaViewer

struct EventReasonTests {
    @Test(arguments: [
        ("sentry_aware_object_detection", "Objekt erkannt", "eye.fill"),
        ("sentry_aware_acc_object_detection", "Objekt nahe Fahrzeug", "eye.fill"),
        ("sentry_aware_body_cam_object_detection", "Person erkannt", "figure.walk"),
        ("sentry_locked_handle_pulled", "Türgriff gezogen", "hand.raised.fill"),
        ("sentry_aware_collision", "Kollision", "exclamationmark.triangle.fill"),
        ("sentry_aware_accel_0.453139", "Erschütterung", "waveform.path.ecg"),
        ("user_interaction_honk", "Hupe betätigt", "speaker.wave.2.fill"),
        ("user_interaction_dashcam_icon_tapped", "Manuell gespeichert", "square.and.arrow.down"),
        ("user_interaction_dashcam_panel_save", "Manuell gespeichert", "square.and.arrow.down"),
        ("user_interaction_dashcam_multifunction_selected", "Manuell gespeichert", "square.and.arrow.down"),
        ("user_interaction_dashcam_launcher_action_tapped", "Manuell gespeichert", "square.and.arrow.down"),
        ("", "Sentry-Ereignis", "video.fill"),
        ("some_unmapped_reason", "Some Unmapped Reason", "video.fill"),
    ])
    func mapsTeslaReasons(raw: String, display: String, icon: String) {
        let reason = EventReason(raw: raw)
        #expect(reason.display == display)
        #expect(reason.systemIcon == icon)
    }

    @Test func readsAcceleration() {
        #expect(EventReason(raw: "sentry_aware_accel_0.453139") == .acceleration(magnitude: 0.453139))
        #expect(EventReason(raw: "sentry_aware_accel_x") == .acceleration(magnitude: nil))
        #expect(EventReason(raw: nil) == .generic)
    }
}
