import CoreHaptics

/// What you feel: a kick for every shot, a knock when it lands, a thump when you're hit, your own heart, and its last beats when you're out.
final class Haptics {
    enum Kind { case shot, heavy, sniper, dry, hit, near, hurt, beat, out, knockout, reload, slide, revive, tick, bang, fizz, empty, magazine }
    private var engine: CHHapticEngine?
    /// 0 off, 1 only when it matters, 2 light, 3 full. See Lab.swift.
    var level = 3
    private static let matters: Set<Kind> = [.hit, .hurt, .out, .knockout, .empty, .magazine, .reload, .slide, .revive, .bang, .fizz]
    private let queue = DispatchQueue(label: "haptics", qos: .userInteractive)

    func start() {
        queue.async {
            guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
            if self.engine == nil {
                self.engine = try? CHHapticEngine()
                self.engine?.playsHapticsOnly = true
                self.engine?.isAutoShutdownEnabled = false
                self.engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
            }
            try? self.engine?.start()
        }
    }
    func stop() { queue.async { self.engine?.stop() } }

    /// power: 0 to 1, for sensations that grow, such as your heart.
    func play(_ kind: Kind, _ power: Float = 1) {
        guard level > 1 || (level == 1 && Self.matters.contains(kind)) else { return }
        let power = level == 2 ? power * 0.45 : power
        var events: [CHHapticEvent] = []
        func tap(_ at: Double, _ p: Float, _ sharp: Float) {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: min(1, p * power)), .init(parameterID: .hapticSharpness, value: sharp)], relativeTime: at))
        }
        func rumble(_ at: Double, _ length: Double, _ p: Float, _ sharp: Float, fade: Float = -1) {
            events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: min(1, p * power)), .init(parameterID: .hapticSharpness, value: sharp), .init(parameterID: .decayTime, value: Float(length)), .init(parameterID: .sustained, value: fade < 0 ? 0 : 1)], relativeTime: at, duration: length))
        }
        switch kind {
        case .shot: tap(0, 1, 0.85); tap(0.018, 0.8, 0.3); rumble(0.012, 0.05, 0.6, 0.22)          // short, so that the hit that follows is felt on its own
        case .heavy: tap(0, 1, 0.3); rumble(0.004, 0.09, 1, 0.08)          // dull and thick
        case .sniper: tap(0, 1, 1); rumble(0.008, 0.16, 1, 0.3); tap(0.46, 0.35, 0.9)          // a crack, the push after it, and the bolt
        case .dry: tap(0, 0.45, 1); tap(0.05, 0.25, 0.9)
        case .empty: tap(0, 1, 1); tap(0.09, 0.9, 0.7); tap(0.28, 0.6, 0.9)          // two hard clacks and a last one: nothing else feels like it
        case .magazine: tap(0, 0.6, 0.8); rumble(0.05, 0.18, 0.3, 0.5); tap(0.3, 1, 0.5)
        case .hit: tap(0.015, 1, 0.9); tap(0.075, 0.7, 0.8)
        case .near: tap(0, 0.55, 1); rumble(0.01, 0.12, 0.35, 0.8)
        case .hurt: tap(0, 1, 0.35); rumble(0, 0.4, 1, 0.1); tap(0.09, 1, 0.15); tap(0.2, 0.7, 0.1)
        case .beat: tap(0, 0.9, 0.12); rumble(0, 0.07, 0.6, 0.05); tap(0.19, 0.6, 0.08)
        case .knockout: tap(0, 1, 0.5); tap(0.09, 1, 0.4); rumble(0.1, 0.45, 0.9, 0.2); tap(0.34, 0.9, 0.2)
        case .reload: tap(0, 0.6, 0.8); rumble(0.05, 0.2, 0.3, 0.5); tap(0.34, 0.9, 0.6); tap(0.72, 1, 0.7)
        case .slide: tap(0.065, 0.6, 0.8); tap(0.21, 0.5, 0.7); tap(0.265, 0.9, 0.6); tap(0.96, 0.8, 0.7); tap(1.025, 1, 0.7)          // the same moments as the clicks in that sound
        case .revive: rumble(0, 0.7, 0.4, 0.2, fade: 1); tap(0.75, 0.8, 0.4)
        case .bang: tap(0, 1, 0.9); rumble(0, 0.25, 1, 0.5); tap(0.05, 1, 0.2); rumble(0.25, 1.1, 0.5, 0.05)
        case .tick: tap(0, 0.6, 0.7)
        case .fizz: rumble(0, 0.12, 0.55, 0.9)          // a short piece of it, played again and again while it fizzes
        case .out:
            rumble(0, 0.8, 1, 0.08, fade: 1)
            // Your heart, further and further apart, and weaker.
            for (i, at) in [1.0, 1.85, 2.85, 4.0, 5.35].enumerated() { let p = 1 - Float(i) * 0.16; tap(at, p, 0.15); rumble(at, 0.11, p, 0.05); tap(at + 0.21, p * 0.7, 0.1) }
        }
        queue.async {
            guard let engine = self.engine, let pattern = try? CHHapticPattern(events: events, parameters: []), let player = try? engine.makePlayer(with: pattern) else { return }
            do { try player.start(atTime: CHHapticTimeImmediate) } catch { try? engine.start(); try? player.start(atTime: CHHapticTimeImmediate) }
        }
    }
}
