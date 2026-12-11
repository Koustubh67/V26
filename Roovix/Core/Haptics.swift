import CoreHaptics
import UIKit

/// Custom CoreHaptics patterns (PRD §2.3): light tap for 1–3, heavy thud for 4,
/// double-boom for 6, sharp buzz when OUT.
@MainActor
final class Haptics {
    static let shared = Haptics()

    private var engine: CHHapticEngine?
    private let supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private var enabled: Bool { AppSettings.shared.hapticsEnabled }

    func prepare() {
        guard supportsHaptics, engine == nil else { return }
        do {
            let engine = try CHHapticEngine()
            engine.isAutoShutdownEnabled = true
            engine.playsHapticsOnly = true
            engine.resetHandler = { [weak engine] in try? engine?.start() }
            try engine.start()
            self.engine = engine
        } catch {
            engine = nil
        }
    }

    // MARK: Simple UI feedback

    func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func tap() { impact(.light, intensity: 0.7) }
    func lockIn() { impact(.rigid, intensity: 1) }

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat = 1) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }

    // MARK: Ball outcomes

    func ball(_ record: BallRecord) {
        switch record.event {
        case .wicket: out()
        case .wide: impact(.soft, intensity: 0.6)
        case .dot: impact(.light, intensity: 0.4)
        case .runs: runs(record.batterMove.number, power: record.powerShot)
        }
    }

    func runs(_ number: Int, power: Bool) {
        switch number {
        case 1...3:
            play([Self.transient(0, intensity: 0.55, sharpness: 0.5)]) { self.impact(.light) }
        case 4:
            play([
                Self.transient(0, intensity: 1.0, sharpness: 0.15),
                Self.continuous(0.01, duration: 0.16, intensity: 0.7, sharpness: 0.1),
            ]) { self.impact(.heavy) }
        case 5:
            play([Self.transient(0, intensity: 0.8, sharpness: 0.35)]) { self.impact(.medium) }
        default:
            var events = [
                Self.transient(0, intensity: 1.0, sharpness: 0.2),
                Self.continuous(0.0, duration: 0.14, intensity: 0.8, sharpness: 0.1),
                Self.transient(0.2, intensity: 1.0, sharpness: 0.3),
                Self.continuous(0.2, duration: 0.22, intensity: 0.9, sharpness: 0.1),
            ]
            if power { events.append(Self.transient(0.45, intensity: 1.0, sharpness: 0.9)) }
            play(events) {
                self.impact(.heavy)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.impact(.heavy) }
            }
        }
    }

    func out() {
        play([
            Self.transient(0, intensity: 1.0, sharpness: 1.0),
            Self.continuous(0.02, duration: 0.32, intensity: 0.9, sharpness: 1.0),
        ]) {
            guard self.enabled else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    func win() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func lose() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    // MARK: Engine plumbing

    private func play(_ events: [CHHapticEvent], fallback: @escaping () -> Void) {
        guard enabled else { return }
        guard let engine else { fallback(); return }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            fallback()
        }
    }

    private static func transient(_ time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time
        )
    }

    private static func continuous(_ time: TimeInterval, duration: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time,
            duration: duration
        )
    }
}
