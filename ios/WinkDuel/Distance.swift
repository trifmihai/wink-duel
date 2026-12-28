import NearbyInteraction

/// How far away each opponent is, measured by radio between the phones: to about 10 cm, in the dark and in bright light alike. Only used for the size of the circle.
/// iPhone 11 and later can do it, except SE, 16e and the like. It asks for permission once. Without it, the circle simply goes by the size of the light.
final class Distance: NSObject, NISessionDelegate {
    /// This phone's half of the key for player `Int`. Send it to them.
    var onKey: ((Int, Data) -> Void)?
    private struct Pair { var session: NISession, theirs: Data? = nil, sentAt = 0.0, last: [Double] = [], at = 0.0 }
    private var pairs: [Int: Pair] = [:], refused = false
    /// Players that are measured at the moment, for the log.
    private(set) var worked = 0

    /// Called about once a second, on the main queue: measure these players, forget everyone else.
    func meet(_ who: [Int]) {
        #if !targetEnvironment(simulator)
        guard !refused, NISession.deviceCapabilities.supportsPreciseDistanceMeasurement else { return }
        for (s, p) in pairs where !who.contains(s) { p.session.invalidate(); pairs[s] = nil }
        for s in who {
            open(s)
            guard var p = pairs[s], clockMs() - p.at > 2000, clockMs() - p.sentAt > 1900, let key = p.session.discoveryToken, let d = try? NSKeyedArchiver.archivedData(withRootObject: key, requiringSecureCoding: true) else { continue }
            p.sentAt = clockMs(); pairs[s] = p; onKey?(s, d)
        }
        #endif
    }
    private func open(_ s: Int) { if pairs[s] == nil { let n = NISession(); n.delegate = self; n.delegateQueue = .main; pairs[s] = Pair(session: n) } }
    /// The other half arrived.
    func key(_ s: Int, _ d: Data) {
        #if !targetEnvironment(simulator)
        guard !refused, NISession.deviceCapabilities.supportsPreciseDistanceMeasurement, pairs[s]?.theirs != d else { return }
        open(s); pairs[s]?.theirs = d; run(s)
        #endif
    }
    private func run(_ s: Int) {
        guard let p = pairs[s], let d = p.theirs, let key = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: d) else { return }
        p.session.run(NINearbyPeerConfiguration(peerToken: key))
    }
    func stop() { for p in pairs.values { p.session.invalidate() }; pairs = [:] }
    /// In metres, the middle of the last three readings. nil: not known right now.
    /// age: how old the last reading may be, in ms.
    func metres(_ s: Int, age: Double = 1000) -> Double? {
        #if targetEnvironment(simulator)
        if let m = Rehearsal.metres { return m }
        #endif
        return pairs[s].flatMap { clockMs() - $0.at < age && !$0.last.isEmpty ? $0.last.sorted()[$0.last.count / 2] : nil }
    }

    private func who(_ n: NISession) -> Int? { pairs.first { $0.value.session === n }?.key }
    func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard let s = who(session), let d = nearbyObjects.compactMap(\.distance).first, d.isFinite, d >= 0 else { return }
        guard var p = pairs[s] else { return }
        if clockMs() - p.at > 1000 { if p.last.isEmpty { worked += 1 }; p.last = [] }
        p.last = Array((p.last + [Double(d)]).suffix(3)); p.at = clockMs(); pairs[s] = p
    }
    func session(_ session: NISession, didRemove nearbyObjects: [NINearbyObject], reason: NINearbyObject.RemovalReason) {
        guard let s = who(session) else { return }
        if reason == .peerEnded { session.invalidate(); pairs[s] = nil } else { run(s) }          // they start again with a new key, or were only out of reach
    }
    func sessionSuspensionEnded(_ session: NISession) { if let s = who(session) { run(s) } }
    func session(_ session: NISession, didInvalidateWith error: Error) {
        if (error as? NIError)?.code == .userDidNotAllow { refused = true; stop() } else if let s = who(session) { pairs[s] = nil }
    }
}
