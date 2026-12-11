import Foundation

/// Emoji players can throw at each other during a match. The raw value is what goes over the
/// wire (`rooms/{id}/reactions/{uid}/e`), so keep the order stable and only append.
enum Reaction: Int, CaseIterable, Identifiable, Hashable {
    case laugh, fire, cool, shocked, clap, angry, pray, strong

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .laugh: return "😂"
        case .fire: return "🔥"
        case .cool: return "😎"
        case .shocked: return "😱"
        case .clap: return "👏"
        case .angry: return "😤"
        case .pray: return "🙏"
        case .strong: return "💪"
        }
    }

    /// Spoken name for VoiceOver.
    var title: String {
        switch self {
        case .laugh: return "Laughing"
        case .fire: return "On fire"
        case .cool: return "Too cool"
        case .shocked: return "Shocked"
        case .clap: return "Well played"
        case .angry: return "Frustrated"
        case .pray: return "Please"
        case .strong: return "Strong"
        }
    }

    /// A fitting comeback when someone sends this at you.
    var comebacks: [Reaction] {
        switch self {
        case .laugh: return [.angry, .cool]
        case .fire: return [.shocked, .strong]
        case .cool: return [.laugh, .angry]
        case .shocked: return [.laugh, .cool]
        case .clap: return [.pray, .cool]
        case .angry: return [.laugh, .cool]
        case .pray: return [.clap, .laugh]
        case .strong: return [.laugh, .fire]
        }
    }
}
