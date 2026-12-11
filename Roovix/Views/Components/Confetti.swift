import SwiftUI

/// Lightweight confetti burst drawn with Canvas. Change `trigger` to fire again.
struct ConfettiBurst: View {
    var trigger: Int
    var colors: [Color] = [Theme.accent, Theme.gold, Theme.sky, Theme.green, Theme.violet, .white]
    var count = 70
    var origin = UnitPoint(x: 0.5, y: 0.32)
    var duration: Double = 2.6

    private struct Particle {
        var angle: Double
        var speed: Double
        var spin: Double
        var size: CGSize
        var colorIndex: Int
        var round: Bool
    }

    @State private var particles: [Particle] = []
    @State private var start = Date.distantPast
    @State private var running = false

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t >= 0, t < duration else { return }
                let fade = max(0, 1 - t / duration)
                let ox = origin.x * size.width
                let oy = origin.y * size.height
                for p in particles {
                    let vx = cos(p.angle) * p.speed
                    let vy = sin(p.angle) * p.speed
                    let x = ox + vx * t
                    let y = oy + vy * t + 0.5 * 900 * t * t
                    var layer = context
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(p.spin * t))
                    let rect = CGRect(x: -p.size.width / 2, y: -p.size.height / 2, width: p.size.width, height: p.size.height)
                    let path = p.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                    layer.fill(path, with: .color(colors[p.colorIndex % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if trigger > 0 { fire() } }
        .onChange(of: trigger) { _ in fire() }
    }

    private func fire() {
        particles = (0..<count).map { _ in
            Particle(
                angle: Double.random(in: (-.pi * 0.92)...(-.pi * 0.08)),
                speed: Double.random(in: 380...820),
                spin: Double.random(in: -9...9),
                size: CGSize(width: Double.random(in: 6...11), height: Double.random(in: 9...16)),
                colorIndex: Int.random(in: 0..<100),
                round: Bool.random() && Bool.random()
            )
        }
        start = Date()
        running = true
        let token = start
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) {
            if start == token { running = false }
        }
    }
}
