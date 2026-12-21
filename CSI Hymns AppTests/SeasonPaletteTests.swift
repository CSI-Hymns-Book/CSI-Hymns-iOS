import XCTest
import SwiftUI
@testable import CSI_Hymns_App

/// Port of Android SeasonPaletteTest (colour roles map to iOS `SeasonScheme`).
@MainActor
final class SeasonPaletteTests: XCTestCase {

    // background, surface, ink, muted, accent, line
    private func tones(_ v: UInt32...) -> SeasonTones {
        SeasonTones(background: v[0], surface: v[1], ink: v[2], muted: v[3], accent: v[4], line: v[5])
    }

    private lazy var lentDark = tones(0xFF1B1420, 0xFF261C2C, 0xFFF2E6EE, 0xFFB9A6B8, 0xFFE8A86E, 0xFF3A2C40)
    private lazy var lentLight = tones(0xFFF6F0F4, 0xFFFFFFFF, 0xFF2A1F2E, 0xFF6F5F70, 0xFF9A5A1E, 0xFFE6DBE3)
    private lazy var fridayDark = tones(0xFF0F0B0E, 0xFF1A1317, 0xFFECE2E4, 0xFFA38E94, 0xFFD0564C, 0xFF2C2026)
    private lazy var fridayLight = tones(0xFFF5EFEF, 0xFFFFFFFF, 0xFF2A1A1E, 0xFF7A6468, 0xFFA83A32, 0xFFE8DCDC)
    private lazy var easterLight = tones(0xFFFBF7EF, 0xFFFFFFFF, 0xFF2A2230, 0xFF7B6F80, 0xFFA87A1C, 0xFFEEE2C8)
    private lazy var easterDark = tones(0xFF1A1612, 0xFF241F19, 0xFFF4ECDC, 0xFFB6AA96, 0xFFE2B24E, 0xFF3A3226)
    private lazy var tideLight = tones(0xFFF5F3EE, 0xFFFFFFFF, 0xFF22262D, 0xFF6E7480, 0xFF3B6488, 0xFFE2DDD0)
    private lazy var tideDark = tones(0xFF11161C, 0xFF1A212A, 0xFFE6EBF1, 0xFF98A4B2, 0xFF86B2D8, 0xFF2A3440)
    private lazy var ascLight = tones(0xFFF4F8FC, 0xFFFFFFFF, 0xFF1D2836, 0xFF66768A, 0xFF2D6AA6, 0xFFDCE8F4)
    private lazy var ascDark = tones(0xFF0F1622, 0xFF172133, 0xFFE8EEF6, 0xFF94A3B8, 0xFF8CBCEC, 0xFF26344A)

    func testEverySeasonMapsToItsLightAndDarkTones() {
        let expected: [(LiturgicalSeason, SeasonTones, SeasonTones)] = [
            (.lent, lentLight, lentDark), (.holyWeek, lentLight, lentDark), (.goodFriday, fridayLight, fridayDark),
            (.holySaturday, lentLight, lentDark), (.easterWeek, easterLight, easterDark),
            (.eastertide, tideLight, tideDark), (.ascension, ascLight, ascDark),
        ]
        for (season, light, dark) in expected {
            XCTAssertEqual(SeasonPalette.forSeason(season).tones(dark: false), light, "\(season) light")
            XCTAssertEqual(SeasonPalette.forSeason(season).tones(dark: true), dark, "\(season) dark")
        }
    }

    func testLentHolyWeekAndHolySaturdayShareOnePalette() {
        XCTAssertEqual(SeasonPalette.forSeason(.lent), SeasonPalette.forSeason(.holyWeek))
        XCTAssertEqual(SeasonPalette.forSeason(.lent), SeasonPalette.forSeason(.holySaturday))
    }

    func testColourSchemeRolesComeFromTheTones() {
        for season in LiturgicalSeason.allCases {
            for dark in [false, true] {
                let t = SeasonPalette.forSeason(season).tones(dark: dark)
                let scheme = SeasonScheme(tones: t, dark: dark)
                XCTAssertEqual(scheme.primary, t.accent)
                XCTAssertEqual(scheme.background, t.background)
                XCTAssertEqual(scheme.onSurface, t.ink)
                XCTAssertEqual(scheme.onSurfaceVariant, t.muted)
                XCTAssertEqual(scheme.outlineVariant, t.line)
                // Light mode paints surfaces with the background tone; dark mode uses the surface tone.
                XCTAssertEqual(scheme.surface, dark ? t.surface : t.background)
            }
        }
    }

    func testTextOnTheAccentIsDarkInkOnlyOnBrightAccents() {
        let ink: UInt32 = 0xFF15110F, white: UInt32 = 0xFFFFFFFF
        let expected: [(SeasonTones, UInt32)] = [
            (lentLight, white), (lentDark, ink), (fridayLight, white), (fridayDark, white),
            (easterLight, white), (easterDark, ink), (tideLight, white), (tideDark, white),
            (ascLight, white), (ascDark, ink),
        ]
        for (t, on) in expected {
            let dark = (t.background >> 16) & 0xFF < 0x80
            XCTAssertEqual(SeasonScheme(tones: t, dark: dark).onPrimary, on, String(t.accent, radix: 16))
        }
    }

    func testHomePanelColoursPerLook() {
        let expected: [(SeasonPanelLook, [UInt32])] = [
            (.dark, [0xFF141017, 0xFFECE4EF, 0x09FFFFFF, 0x12FFFFFF, 0x2BA07AB5, 0xFFDCC2E8]),
            (.light, [0xFFFBF7EF, 0xFF2A2230, 0xFFFFFFFF, 0xFFEEE2C8, 0xFFF6E8C8, 0xFF946510]),
            (.dusk, [0xFF1D1420, 0xFFF3E6E0, 0x0AFFFFFF, 0x12FFFFFF, 0x26F0A07A, 0xFFF6C4A2]),
            (.sky, [0xFFF4F8FC, 0xFF1D2836, 0xFFFFFFFF, 0xFFDCE8F4, 0xFFE1EEFA, 0xFF2D6AA6]),
            (.sea, [0xFFF5F3EE, 0xFF22262D, 0xFFFFFFFF, 0xFFE4DFD2, 0xFFE3EBF2, 0xFF3B6488]),
        ]
        for (look, v) in expected {
            let c = SeasonPanelColors(look)
            let actual = [c.background, c.ink, c.card, c.cardBorder, c.iconBackground, c.icon]
            XCTAssertEqual(actual, v.map { Color(argb: $0) }, "\(look)")
        }
    }
}
