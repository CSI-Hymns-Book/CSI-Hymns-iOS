import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonHeroLayoutTest.
final class SeasonHeroLayoutTests: XCTestCase {

    // iPhone 17 Pro Max class: 440 x 956 pt, 62 pt status bar, 34 pt home indicator.
    private let width: CGFloat = 440
    private let topInset: CGFloat = 62
    private let available: CGFloat = 956 - 34

    func testHeroIsALittleShorterThanTheSceneWhenThePanelFits() {
        let h = seasonHeroHeight(width: width, available: available, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, width * 1.08, accuracy: 0.001)
    }

    func testHeroShrinksWhenThePanelNeedsTheRoom() {
        let h = seasonHeroHeight(width: 375, available: 667, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, 367, accuracy: 0.001)
    }

    func testHeroNeverDropsBelowTheMinimum() {
        let h = seasonHeroHeight(width: 375, available: 400, panelHeight: 300, minimum: 220)
        XCTAssertEqual(h, 220, accuracy: 0.001)
    }

    func testFullHeightHeroShowsTheWholeSceneFromTheScreenTop() {
        let fit = SceneFit(w: width, h: width * 1.2, safeTop: topInset)
        XCTAssertEqual(fit.scale, width / 300, accuracy: 0.0001)
        XCTAssertEqual(fit.dx, 0, accuracy: 0.0001)
        XCTAssertEqual(fit.dy, 0, accuracy: 0.001)
    }

    func testShorterHeroWithoutAKeepLineCropsTheTop() {
        let fit = SceneFit(w: 375, h: 367, safeTop: 20)
        XCTAssertEqual(fit.scale, 1.25, accuracy: 0.0001)
        XCTAssertEqual(fit.dy, -83, accuracy: 0.001)
    }

    func testKeepLineMovesTheSceneBelowTheStatusBarAndCropsTheBottom() {
        let fit = SceneFit(w: 375, h: 367, safeTop: 20, keepTop: 80)
        XCTAssertEqual(fit.dy + 80 * fit.scale, 20 + SceneFit.clearance, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(fit.dy + 360 * fit.scale, 367)
    }

    func testKeepLineAlreadyClearLeavesTheFitAlone() {
        let fit = SceneFit(w: width, h: width * 1.2, safeTop: topInset, keepTop: 80)
        XCTAssertEqual(fit.dy, 0, accuracy: 0.001)
        XCTAssertGreaterThan(fit.dy + 80 * fit.scale, topInset + SceneFit.clearance)
    }

    func testKeepLineNeverUncoversTheTop() {
        let fit = SceneFit(w: 300, h: 360, safeTop: 200, keepTop: 80)
        XCTAssertEqual(fit.dy, 0, accuracy: 0.001)
    }

    func testNoSafeTopIgnoresTheKeepLine() {
        let fit = SceneFit(w: 375, h: 367, safeTop: 0, keepTop: 80)
        XCTAssertEqual(fit.dy, -83, accuracy: 0.001)
    }

    func testAscensionKeepsItsCloudClear() throws {
        let top = try XCTUnwrap(AscensionScene(SceneEnv(texScale: 1)).keepClearTop)
        XCTAssertEqual(top, 32, accuracy: 0.001)
    }

    func testGoodFridayKeepsTheSunAndCentreCrossClear() throws {
        let top = try XCTUnwrap(FridayScene(SceneEnv(texScale: 1)).keepClearTop)
        XCTAssertLessThanOrEqual(top, 80)
        XCTAssertGreaterThan(top, 60)
    }
}
