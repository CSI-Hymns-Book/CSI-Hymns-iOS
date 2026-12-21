import XCTest
import CoreImage
@testable import CSI_Hymns_App

/// Port of Android CarolShareLinkTest.
final class CarolShareLinkTests: XCTestCase {
    private let churchId = UUID(uuidString: "8c153afc-65f5-46ea-96fe-0b0952882e46")!
    private let songId = UUID(uuidString: "03b3291e-0f45-4c57-ab49-86866cfbeea5")!
    private let base = "https://projects.reyziehomelab.com/app-redirection/carols/"

    private var church: CarolChurch { CarolChurch(id: churchId, name: "Church", createdByUserId: UUID()) }
    private var song: CarolSong { CarolSong(id: songId, churchId: churchId, title: "Song", lyrics: "La", createdByUserId: UUID()) }

    private func parse(_ link: String) -> CarolShareTarget? { CarolShareLink.parse(URL(string: link)!) }

    func testWebLinksUseLowercaseIds() {
        XCTAssertEqual(CarolShareLink.webURL().absoluteString, base)
        XCTAssertEqual(CarolShareLink.webURL(churchId: churchId).absoluteString,
                       "\(base)?church=8c153afc-65f5-46ea-96fe-0b0952882e46")
        XCTAssertEqual(CarolShareLink.webURL(churchId: churchId, songId: songId).absoluteString,
                       "\(base)?church=8c153afc-65f5-46ea-96fe-0b0952882e46&song=03b3291e-0f45-4c57-ab49-86866cfbeea5")
    }

    func testReadsBackItsOwnLinks() {
        XCTAssertEqual(CarolShareLink.parse(CarolShareLink.webURL(churchId: churchId, songId: songId)),
                       CarolShareTarget(churchId: churchId, songId: songId))
        XCTAssertEqual(CarolShareLink.parse(CarolShareLink.webURL()), CarolShareTarget())
    }

    func testReadsTheOpenInAppLink() {
        XCTAssertEqual(parse("csihymns://carol_share?church=\(churchId.uuidString)"), CarolShareTarget(churchId: churchId))
    }

    func testIgnoresOtherLinks() {
        XCTAssertNil(parse("csihymns://carols?from=com.reyzie.oneykc"))
        XCTAssertNil(parse("https://example.com/app-redirection/carols/"))
        XCTAssertNil(parse("https://projects.reyziehomelab.com/app-redirection/"))
        XCTAssertNil(parse("http://projects.reyziehomelab.com/app-redirection/carols/"))
    }

    func testDropsIdsThatAreNotUUIDs() {
        XCTAssertEqual(parse("\(base)?church=abc&song=%27%20or%201"), CarolShareTarget())
    }

    func testResolvesToTheSongThenItsChurchThenTheList() {
        let target = CarolShareTarget(churchId: churchId, songId: songId)
        XCTAssertTrue(target.isIn(churches: [church], songs: [song]))
        XCTAssertEqual(target.resolve(churches: [church], songs: [song]), target)
        XCTAssertFalse(target.isIn(churches: [church], songs: []))
        XCTAssertEqual(target.resolve(churches: [church], songs: []), CarolShareTarget(churchId: churchId))
        XCTAssertEqual(target.resolve(churches: [], songs: []), CarolShareTarget())
    }

    func testTheQRCodeScansBackToTheLink() throws {
        let link = CarolShareLink.webURL(churchId: churchId, songId: songId).absoluteString
        let image = try XCTUnwrap(CarolQRCode.image(for: link)?.cgImage)
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let found = detector?.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(found, [link])
    }
}
