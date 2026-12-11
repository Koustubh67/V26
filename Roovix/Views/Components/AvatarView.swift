import SwiftUI

/// Player avatar: an icon on its own colour disc. Every avatar is free.
struct AvatarView: View {
    let avatarId: Int
    var size: CGFloat = 44
    var ring = false

    static let symbols = ["figure.cricket", "bolt.fill", "shield.fill", "trophy.fill", "flame.fill", "crown.fill", "star.fill", "hand.raised.fill"]
    static let names = ["Batter", "Blitz", "Guard", "Champ", "Fire", "Captain", "Star", "Umpire"]
    private static let palettes: [(UInt32, UInt32)] = [
        (0xD4FF00, 0x7CC400),   // Batter — lime
        (0xFFE14D, 0xFFA51F),   // Blitz — yellow
        (0x6FD8FF, 0x2F6BFF),   // Guard — blue
        (0xFFC53D, 0xE07A00),   // Champ — gold
        (0xFF8A5C, 0xFF3D5A),   // Fire — red
        (0xB49CFF, 0x6943FF),   // Captain — violet
        (0xFF9BD2, 0xFF4FA0),   // Star — pink
        (0x5FF2C8, 0x13A98A),   // Umpire — teal
    ]

    static var count: Int { symbols.count }
    static func index(_ id: Int) -> Int { abs(id) % symbols.count }
    static func symbol(for id: Int) -> String { symbols[index(id)] }
    static func name(for id: Int) -> String { names[index(id)] }
    static func color(for id: Int) -> Color { Color(hex: palettes[index(id)].0) }

    var body: some View {
        let palette = Self.palettes[Self.index(avatarId)]
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: palette.0), Color(hex: palette.1)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
            Image(systemName: Self.symbol(for: avatarId))
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundColor(Theme.ink.opacity(0.9))
        }
        .frame(width: size, height: size)
        .overlay(
            Circle()
                .stroke(Color(hex: palette.0), lineWidth: max(2, size * 0.04))
                .padding(-size * 0.09)
                .opacity(ring ? 1 : 0)
        )
        .accessibilityLabel("\(Self.name(for: avatarId)) avatar")
    }
}
