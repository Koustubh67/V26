import AVFoundation

/// Procedural audio — no bundled assets. Short effects are synthesized into PCM buffers
/// once; the crowd bed is a live noise generator whose level swells during tense moments.
@MainActor
final class SoundEngine {
    static let shared = SoundEngine()

    enum Effect: CaseIterable {
        case tap, lock, tick, reveal, bat, four, six, out, wide, win, lose
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private let crowd = CrowdSynth(sampleRate: 44_100)
    private var started = false
    private var baseCrowd: Float = 0
    private var burstWork: DispatchWorkItem?

    private var enabled: Bool { AppSettings.shared.soundEnabled }

    func start() {
        guard !started else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)

        for effect in Effect.allCases {
            buffers[effect] = SynthBank.render(effect, format: format)
        }

        for _ in 0..<4 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }

        let source = AVAudioSourceNode(format: format, renderBlock: CrowdSynth.makeRenderBlock(crowd))
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9

        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.restartIfNeeded() }
        }

        started = true
        restartIfNeeded()
    }

    private func restartIfNeeded() {
        guard started, !engine.isRunning else { return }
        do {
            try engine.start()
            players.forEach { $0.play() }
        } catch {
            // Audio is non-essential; stay silent if the engine can't start.
        }
    }

    func play(_ effect: Effect, volume: Float = 1) {
        guard enabled, started, let buffer = buffers[effect] else { return }
        restartIfNeeded()
        guard engine.isRunning else { return }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    /// Ambient crowd level, 0...1.
    func setCrowd(_ level: Float) {
        baseCrowd = level
        burstWork?.cancel()
        crowd.targetLevel = enabled ? level : 0
        if enabled && level > 0 { restartIfNeeded() }
    }

    /// Brief roar (boundaries, wickets) that settles back to the ambient level.
    func crowdBurst(_ peak: Float = 0.85, duration: Double = 1.3) {
        guard enabled else { return }
        burstWork?.cancel()
        crowd.targetLevel = peak
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.crowd.targetLevel = self.enabled ? self.baseCrowd : 0
        }
        burstWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func playBall(_ record: BallRecord) {
        switch record.event {
        case .wicket:
            play(.out)
            crowdBurst(0.7, duration: 1.0)
        case .wide, .dot:
            play(.wide, volume: 0.7)
        case .runs:
            switch record.batterMove.number {
            case 6:
                play(.six)
                crowdBurst(1.0, duration: 1.8)
            case 4:
                play(.four)
                crowdBurst(0.8, duration: 1.4)
            default:
                play(.bat, volume: 0.6 + Float(record.batterMove.number) * 0.06)
            }
        }
    }
}

// MARK: - Live crowd generator (runs on the audio render thread)

final class CrowdSynth {
    var targetLevel: Float = 0
    private var level: Float = 0
    private var low: Float = 0
    private var mid: Float = 0
    private var phase: Float = 0
    private var seed: UInt32 = 0x9E37_79B9
    private let sampleRate: Float

    init(sampleRate: Float) { self.sampleRate = sampleRate }

    static func makeRenderBlock(_ synth: CrowdSynth) -> AVAudioSourceNodeRenderBlock {
        return { isSilence, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            synth.render(frameCount: Int(frameCount), buffers: buffers)
            isSilence.pointee = false
            return noErr
        }
    }

    private func nextNoise() -> Float {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Float(seed) / Float(UInt32.max) * 2 - 1
    }

    private func render(frameCount: Int, buffers: UnsafeMutableAudioBufferListPointer) {
        let twoPi = Float.pi * 2
        let swellStep = twoPi * 0.31 / sampleRate
        for frame in 0..<frameCount {
            level += (targetLevel - level) * 0.00008
            let white = nextNoise()
            low += 0.018 * (white - low)
            mid += 0.11 * (white - mid)
            phase += swellStep
            if phase > twoPi { phase -= twoPi }
            let swell = 0.82 + 0.18 * sin(phase)
            let murmur = low * 2.6 + (mid - low) * 0.55
            let sample = murmur * level * swell * 0.55
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                data[frame] = sample
            }
        }
    }
}

// MARK: - Effect synthesis

private enum SynthBank {
    static func render(_ effect: SoundEngine.Effect, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sr = Float(format.sampleRate)
        var noiseSeed: UInt32 = 0x1234_5678
        func noise() -> Float {
            noiseSeed ^= noiseSeed << 13
            noiseSeed ^= noiseSeed >> 17
            noiseSeed ^= noiseSeed << 5
            return Float(noiseSeed) / Float(UInt32.max) * 2 - 1
        }
        func sine(_ f: Float, _ t: Float) -> Float { sin(2 * .pi * f * t) }

        let duration: Float
        var generator: (Float) -> Float

        switch effect {
        case .tap:
            duration = 0.05
            generator = { t in sine(1400, t) * exp(-t * 90) * 0.35 }
        case .lock:
            duration = 0.14
            generator = { t in
                let a = sine(880, t) * exp(-t * 60)
                let b = t > 0.04 ? sine(1320, t - 0.04) * exp(-(t - 0.04) * 55) : 0
                return (a + b) * 0.3
            }
        case .tick:
            duration = 0.04
            generator = { t in sine(2200, t) * exp(-t * 140) * 0.3 }
        case .reveal:
            duration = 0.32
            var lp: Float = 0
            generator = { t in
                let alpha = 0.02 + 0.25 * (t / 0.32)
                lp += alpha * (noise() - lp)
                let env = sin(.pi * t / 0.32)
                return lp * env * 0.6
            }
        case .bat:
            duration = 0.3
            generator = { t in
                let crack = noise() * exp(-t * 70) * 0.55
                let thump = sine(170, t) * exp(-t * 22) * 0.5
                let ring = sine(2100, t) * exp(-t * 38) * 0.18
                return crack + thump + ring
            }
        case .four:
            duration = 0.5
            generator = { t in
                let crack = noise() * exp(-t * 55) * 0.65
                let thump = sine(140, t) * exp(-t * 14) * 0.6
                let ring = sine(1900, t) * exp(-t * 30) * 0.2
                return crack + thump + ring
            }
        case .six:
            duration = 0.9
            generator = { t in
                let crack = noise() * exp(-t * 50) * 0.65
                let boom1 = sine(62, t) * exp(-t * 6) * 0.7
                let t2 = t - 0.2
                let boom2 = t2 > 0 ? sine(55, t2) * exp(-t2 * 5) * 0.7 : 0
                let ring = sine(2300, t) * exp(-t * 25) * 0.18
                return crack + boom1 + boom2 + ring
            }
        case .out:
            duration = 0.6
            var phase: Float = 0
            generator = { t in
                let freq = 520 - 360 * min(1, t / 0.45)
                phase += 2 * .pi * freq / sr
                let square: Float = sin(phase) >= 0 ? 1 : -1
                let tone = square * exp(-t * 4) * 0.16
                let clatter = noise() * exp(-t * 28) * 0.45
                return tone + clatter
            }
        case .wide:
            duration = 0.32
            var phase: Float = 0
            generator = { t in
                let freq: Float = t < 0.14 ? 1250 : 940
                phase += 2 * .pi * freq / sr
                let env = min(1, t * 60) * exp(-t * 5)
                return sin(phase) * env * 0.22
            }
        case .win:
            duration = 0.9
            let notes: [Float] = [523.25, 659.25, 783.99, 1046.5]
            generator = { t in
                let index = min(notes.count - 1, Int(t / 0.13))
                let local = t - Float(index) * 0.13
                let decay: Float = index == notes.count - 1 ? 3.5 : 14
                let f = notes[index]
                return (sine(f, local) + 0.4 * sine(f * 2, local)) * exp(-local * decay) * 0.3
            }
        case .lose:
            duration = 0.85
            let notes: [Float] = [392.0, 311.13, 261.63]
            generator = { t in
                let index = min(notes.count - 1, Int(t / 0.2))
                let local = t - Float(index) * 0.2
                let decay: Float = index == notes.count - 1 ? 3 : 8
                let f = notes[index]
                let tri = asin(sin(2 * .pi * f * local)) * (2 / .pi)
                return tri * exp(-local * decay) * 0.3
            }
        }

        let frames = AVAudioFrameCount(duration * sr)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let fadeOut = Int(sr * 0.01)
        for i in 0..<Int(frames) {
            var sample = generator(Float(i) / sr)
            let remaining = Int(frames) - i
            if remaining < fadeOut { sample *= Float(remaining) / Float(fadeOut) }
            data[i] = max(-1, min(1, sample))
        }
        return buffer
    }
}
