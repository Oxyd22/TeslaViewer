/// Die sechs Tesla-Kameras. Der Rohwert ist der Namensteil im Dateinamen, die Reihenfolge der
/// Fälle ist die Rangfolge, wenn mehrere Kameras als Taktgeber infrage kommen.
nonisolated enum Camera: String, CaseIterable, Sendable {
    case front
    case back
    case leftPillar = "left_pillar"
    case rightPillar = "right_pillar"
    case leftRepeater = "left_repeater"
    case rightRepeater = "right_repeater"

    /// Obere Reihe blickt nach vorn, untere nach hinten.
    static let grid: [[Camera]] = [
        [.leftPillar, .front, .rightPillar],
        [.leftRepeater, .back, .rightRepeater],
    ]

    var label: String {
        switch self {
        case .front: "Front"
        case .back: "Hinten"
        case .leftPillar: "Links vorne"
        case .rightPillar: "Rechts vorne"
        case .leftRepeater: "Links hinten"
        case .rightRepeater: "Rechts hinten"
        }
    }
}
