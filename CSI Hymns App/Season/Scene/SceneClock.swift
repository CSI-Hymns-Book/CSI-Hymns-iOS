import Foundation

/// Intro state of a hero scene.
nonisolated enum IntroPhase: Sendable { case none, before, playing, settled }

/// Intro timings in seconds: run at full frame rate until `fullRateUntil`, switch the
/// hero text at `flipAt`, and treat the scene as settled from `settleAt` (where every
/// curve has saturated, so jumping to SETTLED_PROGRESS is invisible).
nonisolated struct IntroTiming: Equatable, Sendable {
    let fullRateUntil: Float
    let flipAt: Float
    let settleAt: Float
}

nonisolated let TOMB_TIMING = IntroTiming(fullRateUntil: 4.2, flipAt: 2.4, settleAt: 4.2)
nonisolated let ASCENSION_TIMING = IntroTiming(fullRateUntil: 7.6, flipAt: 4.2, settleAt: 14)

nonisolated func introTimingFor(_ kind: SeasonSceneKind) -> IntroTiming? {
    switch kind {
    case .tomb: return TOMB_TIMING
    case .ascension: return ASCENSION_TIMING
    default: return nil
    }
}

/// Ambient time used for still frames (matches the mockup's reduced-motion frame).
nonisolated let STILL_T: Float = 8

/// Largest frame gap the clock will accept; longer gaps (app paused, idle) are treated as this.
nonisolated private let maxFrameGapS: Float = 0.25

/// Plain clock for a hero scene: ambient time plus intro progress. Pure logic so it can be
/// unit tested; the hero view reads it while drawing.
nonisolated final class SceneClock {
    private let timing: IntroTiming?
    private(set) var phase: IntroPhase
    private(set) var t: Float = STILL_T
    private(set) var progress: Float
    private var lastNanos: Int64 = -1

    init(_ timing: IntroTiming?, _ startPhase: IntroPhase) {
        self.timing = timing
        let start: IntroPhase = timing == nil ? .none : startPhase
        phase = start
        progress = Self.progressFor(start)
    }

    /// True once the hero text should show the after/risen state.
    var flipped: Bool {
        switch phase {
        case .settled: return true
        case .playing: return timing.map { progress >= $0.flipAt } ?? false
        default: return false
        }
    }

    /// True while the intro wants every frame (not throttled to the ambient rate).
    var fullRate: Bool {
        guard phase == .playing, let timing else { return false }
        return progress < timing.fullRateUntil
    }

    var introRunning: Bool { phase == .playing }

    /// Advances to the frame at `nanos`.
    func frame(_ nanos: Int64) {
        let dt: Float = lastNanos < 0 ? 0 : clampTo(Float(Double(nanos - lastNanos) / 1e9), 0, maxFrameGapS)
        lastNanos = nanos
        t += dt
        if phase == .playing {
            progress += dt
            if let timing, progress >= timing.settleAt { settle() }
        }
    }

    /// Forget the last frame time so a pause does not show up as a jump.
    func resetGap() { lastNanos = -1 }

    /// Plays the intro again from the start (play button, or coming back to the app).
    func replay() {
        guard timing != nil else { return }
        phase = .playing
        progress = 0
        resetGap()
    }

    /// Tap during the intro: jump to the end.
    func skip() {
        if phase == .playing { settle() }
    }

    /// Still frame for Effects Off: ambient time fixed, any running intro completed.
    func still() {
        t = STILL_T
        skip()
    }

    private func settle() {
        phase = .settled
        progress = SETTLED_PROGRESS
    }

    private static func progressFor(_ p: IntroPhase) -> Float {
        switch p {
        case .none, .before: return BEFORE_PROGRESS
        case .playing: return 0
        case .settled: return SETTLED_PROGRESS
        }
    }
}

/// Resolves the starting phase from the hero's parameters.
nonisolated func startPhaseFor(_ kind: SeasonSceneKind, intro: Bool, settled: Bool, animate: Bool) -> IntroPhase {
    if introTimingFor(kind) == nil { return .none }
    if settled { return .settled }
    if intro && animate { return .playing }
    if intro { return .settled }
    return .before
}
