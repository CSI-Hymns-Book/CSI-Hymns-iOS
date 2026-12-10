import XCTest
@testable import CSI_Hymns_App

/// Port of Android SceneMathTest.
final class SceneMathTests: XCTestCase {

    func testRngWithSameSeedYieldsSameSequenceIn0To1() {
        let a = SceneRng(23), b = SceneRng(23)
        for _ in 0..<1000 {
            let x = a.next()
            XCTAssertEqual(x, b.next())
            XCTAssertTrue(x >= 0 && x < 1)
        }
    }

    func testRngMatchesTheMockupXorshiftForSeed1() {
        // JS: s=1; s^=s<<13 -> 8193; s^=s>>>17 -> 8193; s^=s<<5 -> 270369; 270369 / 2^32
        XCTAssertEqual(Double(SceneRng(1).next()), 270369.0 / 4294967296.0, accuracy: 1e-9)
    }

    func testNoiseIsDeterministicPerSeedAndDiffersBetweenSeeds() {
        let n1 = SceneNoise(11), n2 = SceneNoise(11), other = SceneNoise(12)
        for i in 0..<50 {
            let x = Float(i) * 0.37, y = Float(i) * 0.11 + 3
            XCTAssertEqual(n1.fbm(x, y), n2.fbm(x, y))
        }
        XCTAssertNotEqual(n1.fbm(1.3, 2.7), other.fbm(1.3, 2.7))
    }

    func testNoiseAndFbmStayWithin0To1() {
        let n = SceneNoise(31)
        for i in -200..<200 {
            let v = n.n(Float(i) * 0.173, Float(i) * -0.29)
            let f = n.fbm(Float(i) * 0.05, Float(i) * 0.07, 5)
            XCTAssertTrue((0...1).contains(v))
            XCTAssertTrue((0...1).contains(f))
        }
    }

    func testNoiseEqualsLatticeValuesAtIntegerPoints() {
        let n = SceneNoise(4)
        XCTAssertEqual(n.n(3, 5), n.n(3.0001, 5.0001), accuracy: 1e-3)
    }

    func testEasingCurvesMap0To0And1To1AndStayInRange() {
        let curves: [(Float) -> Float] = [sm, eo, ei, eio]
        for f in curves {
            XCTAssertEqual(f(0), 0, accuracy: 1e-6)
            XCTAssertEqual(f(1), 1, accuracy: 1e-6)
            for i in 0...100 { XCTAssertTrue((-1e-6...1.000001).contains(f(Float(i) / 100))) }
        }
        XCTAssertEqual(eio(0.5), 0.5, accuracy: 1e-6)
    }

    func testSegClampsAndBellPeaksAtCentre() {
        XCTAssertEqual(seg(-5, 1, 3), 0)
        XCTAssertEqual(seg(2, 1, 3), 0.5, accuracy: 1e-6)
        XCTAssertEqual(seg(99, 1, 3), 1)
        XCTAssertEqual(bell(1.3, 1.3, 0.25), 1, accuracy: 1e-6)
        XCTAssertTrue(bell(2, 1.3, 0.25) < 0.1)
    }

    func testMixColorInterpolatesChannels() {
        let c = mixColor(rgb(0x000000), rgb(0xFF8040), 0.5)
        XCTAssertEqual(colorR(c), 127)
        XCTAssertEqual(colorG(c), 64)
        XCTAssertEqual(colorB(c), 32)
        XCTAssertEqual((withAlpha(0xFFFFFF, 0.5) >> 24) & 0xFF, 0x80)
    }

    func testYAtInterpolatesPackedPolyline() {
        let pts: [Float] = [0, 0, 10, 10, 20, 0]
        XCTAssertEqual(yAt(pts, 5), 5, accuracy: 1e-6)
        XCTAssertEqual(yAt(pts, 15), 5, accuracy: 1e-6)
    }

    func testBandCropWindowIsClampedToTheScene() {
        XCTAssertEqual(bandTop(20, 100), 0)
        XCTAssertEqual(bandTop(350, 100), SCENE_H - 100)
        XCTAssertEqual(bandTop(196, 100), 146)
    }

    func testTombIntroFlipsAt2_4sAndSettlesAt4_2s() {
        let clock = SceneClock(TOMB_TIMING, .playing)
        var nanos: Int64 = 0
        clock.frame(nanos)
        while clock.progress < 2.3 { nanos += 16_000_000; clock.frame(nanos) }
        XCTAssertFalse(clock.flipped)
        XCTAssertTrue(clock.fullRate)
        for _ in 0..<20 { nanos += 16_000_000; clock.frame(nanos) }
        XCTAssertTrue(clock.flipped)
        for _ in 0..<200 { nanos += 16_000_000; clock.frame(nanos) }
        XCTAssertEqual(clock.phase, .settled)
        XCTAssertEqual(clock.progress, SETTLED_PROGRESS)
    }

    func testSkipSettlesIntroAndLongPausesDoNotJumpProgress() {
        let clock = SceneClock(ASCENSION_TIMING, .playing)
        clock.frame(0)
        clock.frame(60_000_000_000)
        XCTAssertTrue(clock.progress <= 0.25)
        clock.skip()
        XCTAssertTrue(clock.flipped)
        XCTAssertEqual(clock.progress, SETTLED_PROGRESS)
    }

    func testReplayRunsASettledIntroAgainFromTheStart() {
        let clock = SceneClock(TOMB_TIMING, .settled)
        clock.replay()
        XCTAssertEqual(clock.phase, .playing)
        XCTAssertEqual(clock.progress, 0)
        XCTAssertFalse(clock.flipped)
    }

    func testReplayDoesNothingForASceneWithoutAnIntro() {
        let clock = SceneClock(nil, .playing)
        clock.replay()
        XCTAssertEqual(clock.phase, .none)
    }

    func testStartPhaseFollowsHeroParameters() {
        XCTAssertEqual(startPhaseFor(.road, intro: true, settled: false, animate: true), .none)
        XCTAssertEqual(startPhaseFor(.tomb, intro: false, settled: false, animate: true), .before)
        XCTAssertEqual(startPhaseFor(.tomb, intro: true, settled: false, animate: true), .playing)
        XCTAssertEqual(startPhaseFor(.ascension, intro: true, settled: false, animate: false), .settled)
        XCTAssertEqual(startPhaseFor(.ascension, intro: false, settled: true, animate: true), .settled)
    }
}
