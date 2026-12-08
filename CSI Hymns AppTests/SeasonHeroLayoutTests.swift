import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonHeroLayoutTest.
final class SeasonHeroLayoutTests: XCTestCase {

    // iPhone 17 Pro Max class: 440 x 956 pt, 62 pt status bar, 34 pt home indicator.
    private let width: CGFloat = 440
    private let topInset: CGFloat = 62
    private let available: CGFloat = 956 - 34

    func testHeroShowsTheWholeSceneBelowTheStatusBarWhenThePanelFits() {
        let h = seasonHeroHeight(width: width, available: available, topInset: topInset, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, topInset + width * 1.2, accuracy: 0.001)
    }

    func testHeroShrinksSoThePanelStillFits() {
        let h = seasonHeroHeight(width: 375, available: 667 - 0, topInset: 20, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, 367, accuracy: 0.001)
    }

    func testHeroNeverGoesBelowTheMinimum() {
        let h = seasonHeroHeight(width: 375, available: 400, topInset: 20, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, 220)
    }

    func testWholeSceneFitsTheAreaBelowTheBandWithoutCropping() {
        let fit = SceneFit(w: width, h: topInset + width * 1.2, band: topInset)
        XCTAssertEqual(fit.scale, width / 300, accuracy: 0.0001)
        XCTAssertEqual(fit.dx, 0, accuracy: 0.0001)
        XCTAssertEqual(fit.dy, topInset, accuracy: 0.0001)
    }

    func testShorterHeroCropsOnlyTheSceneTop() {
        let fit = SceneFit(w: width, h: topInset + 400, band: topInset)
        // Width decides the scale; the scene is anchored at the bottom, so only its top is cut.
        XCTAssertEqual(fit.scale, width / 300, accuracy: 0.0001)
        XCTAssertEqual(fit.dx, 0, accuracy: 0.0001)
        XCTAssertEqual(fit.dy + 360 * fit.scale, topInset + 400, accuracy: 0.0001)
        XCTAssertLessThan(fit.dy, topInset)
    }

    func testNoBandKeepsThePlainCoverFit() {
        let fit = SceneFit(w: 400, h: 300)
        XCTAssertEqual(fit.band, 0)
        XCTAssertEqual(fit.scale, max(400 / 300, 300 / 360), accuracy: 0.0001)
        XCTAssertEqual(fit.dy, 300 - 360 * fit.scale, accuracy: 0.0001)
    }

    func testBandColourIsTheTopOfEachSceneSky() {
        XCTAssertEqual(sceneTopSky(.ascension, SETTLED_PROGRESS), rgb(0x3A74B8))
        XCTAssertEqual(sceneTopSky(.garden, SETTLED_PROGRESS), rgb(0x7EA8D6))
        XCTAssertEqual(sceneTopSky(.road, 0), rgb(0x0E0A1D))
    }

    func testTombBandFollowsTheNightToDayBlend() {
        XCTAssertEqual(sceneTopSky(.tomb, BEFORE_PROGRESS), rgb(0x05040E))
        XCTAssertEqual(sceneTopSky(.tomb, SETTLED_PROGRESS), rgb(0x7EA8D6))
        let mid = sceneTopSky(.tomb, 2)
        XCTAssertNotEqual(mid, rgb(0x05040E))
        XCTAssertNotEqual(mid, rgb(0x7EA8D6))
    }
}
