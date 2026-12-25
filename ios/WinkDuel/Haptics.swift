import CoreHaptics

/// Vibration: a kick for every shot, a thump when you're hit, and a failing heartbeat when you're knocked out.
final class Haptics {
    private var engine: CHHapticEngine?

    func start() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
        }
        try? engine?.start()
    }
    func play(_ kind: String) {
        var events: [CHHapticEvent] = []
        func tap(_ at: Double, _ power: Float, _ sharp: Float) {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: power), .init(parameterID: .hapticSharpness, value: sharp)], relativeTime: at))
        }
        func rumble(_ at: Double, _ length: Double, _ power: Float, _ sharp: Float) {
            events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: power), .init(parameterID: .hapticSharpness, value: sharp)], relativeTime: at, duration: length))
        }
        switch kind {
        case "shot": tap(0, 1, 0.75); rumble(0.012, 0.07, 0.55, 0.25)
        case "hurt": tap(0, 1, 0.3); rumble(0, 0.22, 1, 0.15); tap(0.13, 0.7, 0.2)
        case "beat": tap(0, 0.8, 0.1)
        case "out":
            rumble(0, 0.55, 1, 0.1)
            for (i, at) in [0.9, 1.75, 2.75, 3.9].enumerated() { let p = 1 - Float(i) * 0.2; tap(at, p, 0.15); rumble(at, 0.1, p, 0.05); tap(at + 0.2, p * 0.7, 0.1) }
        default: return
        }
        if let pattern = try? CHHapticPattern(events: events, parameters: []), let player = try? engine?.makePlayer(with: pattern) {
            do { try player.start(atTime: CHHapticTimeImmediate) } catch { try? engine?.start(); try? player.start(atTime: CHHapticTimeImmediate) }
        }
    }
}
