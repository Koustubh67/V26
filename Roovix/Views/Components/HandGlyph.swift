import SwiftUI

/// A stylised hand built from shapes so every finger can animate between folded and
/// extended. Hand-cricket signs: 1–4 = fingers, 5 = open palm, 6 = thumbs-up.
/// `number == nil` (or 0) draws a closed fist.
struct HandGlyph: View {
    var number: Int?
    var tint: Color = Theme.accent
    var size: CGFloat = 110
    /// Line between fingers; defaults to the app background so the hand reads on dark screens.
    var outlineColor: Color?

    /// Extension per digit: index, middle, ring, pinky, thumb.
    private var extensions: [CGFloat] {
        switch number {
        case 1: return [1, 0, 0, 0, 0]
        case 2: return [1, 1, 0, 0, 0]
        case 3: return [1, 1, 1, 0, 0]
        case 4: return [1, 1, 1, 1, 0]
        case 5: return [1, 1, 1, 1, 1]
        case 6: return [0, 0, 0, 0, 1]
        default: return [0, 0, 0, 0, 0]
        }
    }

    private var outline: Color { outlineColor ?? Theme.background.opacity(0.55) }

    var body: some View {
        let u = size
        ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { index in
                finger(index, unit: u)
            }
            // Wrist
            RoundedRectangle(cornerRadius: u * 0.04)
                .fill(tint.opacity(0.75))
                .frame(width: u * 0.44, height: u * 0.16)
                .offset(x: u * 0.31, y: u * 1.07)
            // Palm
            RoundedRectangle(cornerRadius: u * 0.14)
                .fill(tint)
                .overlay(RoundedRectangle(cornerRadius: u * 0.14).stroke(outline, lineWidth: u * 0.014))
                .frame(width: u * 0.66, height: u * 0.5)
                .offset(x: u * 0.2, y: u * 0.62)
            // Knuckle line when the fingers are curled
            Capsule()
                .fill(outline)
                .frame(width: u * 0.5, height: u * 0.014)
                .offset(x: u * 0.28, y: u * 0.74)
                .opacity(extensions[0...3].allSatisfy { $0 == 0 } ? 0.8 : 0)
            thumb(unit: u)
        }
        .frame(width: u, height: u * 1.23, alignment: .topLeading)
        .animation(.spring(response: 0.38, dampingFraction: 0.62), value: number)
    }

    private func finger(_ index: Int, unit u: CGFloat) -> some View {
        let fullLengths: [CGFloat] = [0.5, 0.56, 0.52, 0.4]
        let folded: CGFloat = 0.17
        let length = folded + (fullLengths[index] - folded) * extensions[index]
        let width: CGFloat = 0.135
        let x: CGFloat = 0.2225 + CGFloat(index) * 0.16
        let bottom: CGFloat = 0.76
        return Capsule()
            .fill(tint)
            .overlay(Capsule().stroke(outline, lineWidth: u * 0.014))
            .frame(width: width * u, height: length * u)
            .offset(x: x * u, y: (bottom - length) * u)
    }

    private func thumb(unit u: CGFloat) -> some View {
        let ext = extensions[4]
        let thumbsUp = number == 6
        let folded = ext == 0
        let length: CGFloat = folded ? 0.3 : (thumbsUp ? 0.46 : 0.4)
        let angle: Double = folded ? 62 : (thumbsUp ? -6 : -42)
        let width: CGFloat = folded ? 0.14 : 0.15
        let anchorX: CGFloat = folded ? 0.25 : 0.27
        let anchorY: CGFloat = folded ? 0.94 : 0.9
        return Capsule()
            .fill(tint)
            // A tucked thumb sits slightly "behind" the knuckles — shade it so it reads as a thumb.
            .overlay(Capsule().fill(Color.black.opacity(folded ? 0.1 : 0)))
            .overlay(Capsule().stroke(outline, lineWidth: u * 0.014))
            .frame(width: width * u, height: length * u)
            .rotationEffect(.degrees(angle), anchor: .bottom)
            .offset(x: (anchorX - width / 2) * u, y: (anchorY - length) * u)
    }
}

/// Hand that "pumps" up and down while waiting, like a real hand-cricket shake.
struct PumpingHand: View {
    var number: Int?
    var tint: Color
    var size: CGFloat
    var pumping: Bool
    var outlineColor: Color?

    @State private var up = false

    var body: some View {
        HandGlyph(number: number, tint: tint, size: size, outlineColor: outlineColor)
            .offset(y: pumping && up ? -size * 0.08 : 0)
            .rotationEffect(.degrees(pumping && up ? -4 : 0), anchor: .bottom)
            .onAppear { restart() }
            .onChange(of: pumping) { _ in restart() }
    }

    private func restart() {
        if pumping {
            up = false
            withAnimation(.easeInOut(duration: 0.28).repeatForever(autoreverses: true)) { up = true }
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { up = false }
        }
    }
}

#Preview {
    ZStack {
        Theme.background.ignoresSafeArea()
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 24) {
            ForEach([nil, 1, 2, 3, 4, 5, 6] as [Int?], id: \.self) { n in
                VStack {
                    HandGlyph(number: n, size: 70)
                    Text(n.map(String.init) ?? "fist").font(.ui(12)).foregroundColor(.white)
                }
            }
        }
        .padding()
    }
}
