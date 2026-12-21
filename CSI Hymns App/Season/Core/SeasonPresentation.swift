import Foundation

/// The painted season scenes that can be shown in the hero and in bands.
nonisolated enum SeasonSceneKind: String, CaseIterable, Sendable {
    case road = "ROAD", friday = "FRIDAY", tomb = "TOMB", garden = "GARDEN"
    case emmaus = "EMMAUS", galilee = "GALILEE", ascension = "ASCENSION"
}

nonisolated enum SeasonEmblem: Sendable { case lamp, palm, cross, lily, fish, cloud }

/// Home panel look under the painted scene (the mockup's ui-* themes).
nonisolated enum SeasonPanelLook: Sendable { case dark, light, dusk, sea, sky }

/// Words and pictures for one season day. `introKey` marks a day that plays a one-time intro.
nonisolated struct SeasonPresentation: Equatable, Sendable {
    var scene: SeasonSceneKind
    var emblem: SeasonEmblem
    var chip: String
    var small: String
    var title: String
    var sub: String
    var order: String
    var panel: SeasonPanelLook
    /// Name of the list/strip badge on inner screens.
    var badge: String
    /// Logical y the inner-screen strip is cropped around.
    var bandCenterY: Float
    var introKey: String? = nil
}

nonisolated enum SeasonTexts {
    private static let towardJerusalemFrom = 35
    private static let emmausUntil = 21
    private static let maundyThursdayOffset = 3

    private static func plural(_ n: Int, _ word: String) -> String { n == 1 ? "\(n) \(word)" : "\(n) \(word)s" }

    /// What the home and inner screens show. `introDone` = the intro has passed its switch point.
    static func present(_ day: SeasonDay, introDone: Bool = true) -> SeasonPresentation {
        switch day.season {
        case .lent: return lent(day)
        case .holyWeek: return holyWeek(day)
        case .goodFriday:
            return SeasonPresentation(
                scene: .friday, emblem: .cross, chip: "Good Friday",
                small: "Holy Week · Good Friday", title: "It is finished",
                sub: "John 19:30 · the sixth to the ninth hour", order: "Three hours",
                panel: .dark, badge: "Good Friday", bandCenterY: 128
            )
        case .holySaturday: return holySaturday()
        case .easterWeek: return easterWeek(day, introDone: introDone)
        case .eastertide: return eastertide(day)
        case .ascension: return ascension(day, introDone: introDone)
        }
    }

    private static func lent(_ day: SeasonDay) -> SeasonPresentation {
        let n = day.lentDay
        let near = n >= towardJerusalemFrom
        let title: String
        let sub: String
        if near {
            title = "Toward Jerusalem"; sub = "He stedfastly set his face to go · Luke 9:51"
        } else if day.isLaetare {
            title = "Rejoice"; sub = "Rejoice ye with Jerusalem · Isaiah 66:10"
        } else {
            title = "The wilderness"; sub = "Forty days and forty nights · Matthew 4:2"
        }
        return SeasonPresentation(
            scene: .road, emblem: .lamp,
            chip: day.isLaetare ? "Laetare Sunday" : "Day \(n) of 40",
            small: day.isLaetare ? "Lent · Laetare Sunday" : "Lent · day \(n) of 40",
            title: title, sub: sub, order: "Lenten service", panel: .dusk,
            badge: "Day \(n)", bandCenterY: 196
        )
    }

    private static func holyWeek(_ day: SeasonDay) -> SeasonPresentation {
        let maundy = day.date == day.easter.minusDays(maundyThursdayOffset)
        let chip: String, title: String, sub: String
        if day.isPalmSunday {
            (chip, title, sub) = ("Palm Sunday", "Hosanna", "Blessed is he that cometh · Matthew 21:9")
        } else if maundy {
            (chip, title, sub) = ("Maundy Thursday", "In remembrance", "This do in remembrance of me · Luke 22:19")
        } else {
            (chip, title, sub) = ("Holy Week", "Toward Jerusalem", "He stedfastly set his face to go · Luke 9:51")
        }
        return SeasonPresentation(
            scene: .road, emblem: day.isPalmSunday ? .palm : .lamp,
            chip: chip,
            small: day.isPalmSunday || maundy ? "Holy Week · \(chip)" : "Holy Week · day \(day.lentDay) of 40",
            title: title, sub: sub,
            order: "Holy Week", panel: .dusk, badge: chip, bandCenterY: 196
        )
    }

    private static func holySaturday() -> SeasonPresentation {
        SeasonPresentation(
            scene: .tomb, emblem: .lily, chip: "Holy Saturday",
            small: "Holy Week · Holy Saturday", title: "The stone is sealed",
            sub: "Matthew 27:66 · Easter dawns tomorrow", order: "Easter vigil",
            panel: .dark, badge: "Holy Saturday", bandCenterY: 200
        )
    }

    private static func easterWeek(_ day: SeasonDay, introDone: Bool) -> SeasonPresentation {
        if day.isEasterDay {
            let key = "easter_\(day.easter)"
            if !introDone {
                var sealed = holySaturday()
                sealed.introKey = key
                return sealed
            }
            return SeasonPresentation(
                scene: .tomb, emblem: .lily, chip: "He is risen",
                small: "Easter Sunday", title: "He is risen", sub: "Matthew 28:6 · Christ is risen indeed",
                order: "Easter service", panel: .light, badge: "He is risen",
                bandCenterY: 200, introKey: key
            )
        }
        return SeasonPresentation(
            scene: .garden, emblem: .lily, chip: "Day \(day.eastertideDay) of 40",
            small: "Easter week · day \(day.eastertideDay) of 40", title: "He is risen",
            sub: "Matthew 28:6 · Ascension in \(plural(day.daysToAscension, "day"))",
            order: "Easter service", panel: .light, badge: "He is risen", bandCenterY: 200
        )
    }

    private static func eastertide(_ day: SeasonDay) -> SeasonPresentation {
        let emmaus = day.eastertideDay <= emmausUntil
        let ref = emmaus ? "Luke 24:32" : "John 21:12"
        return SeasonPresentation(
            scene: emmaus ? .emmaus : .galilee,
            emblem: .fish, chip: "Day \(day.eastertideDay) of 40",
            small: "Eastertide · day \(day.eastertideDay) of 40",
            title: emmaus ? "The road to Emmaus" : "Breakfast by the sea",
            sub: "\(ref) · Ascension in \(plural(day.daysToAscension, "day"))",
            order: "Sunday", panel: emmaus ? .dusk : .sea,
            badge: "Day \(day.eastertideDay)", bandCenterY: 236
        )
    }

    private static func ascension(_ day: SeasonDay, introDone: Bool) -> SeasonPresentation {
        let risen = introDone || !day.isAscensionDay
        let pentecost = plural(day.daysToPentecost, "day")
        return SeasonPresentation(
            scene: .ascension, emblem: .cloud, chip: "Ascension",
            small: day.isAscensionDay ? "Ascension Day · the fortieth day" : "Ascensiontide",
            title: risen ? "He ascended" : "He was taken up",
            sub: risen ? "Acts 1:11 · Pentecost in \(pentecost)" : "Acts 1:9 · Pentecost in \(pentecost)",
            order: "Ascension", panel: .sky, badge: "Ascension", bandCenterY: 120,
            introKey: day.isAscensionDay ? "ascension_\(day.date)" : nil
        )
    }

    /// Header for the season hymn list (inner screens).
    static func listTitle(_ season: LiturgicalSeason) -> String {
        switch season {
        case .lent: return "Lenten hymns"
        case .holyWeek, .goodFriday: return "Passion hymns"
        case .holySaturday, .easterWeek: return "Easter hymns"
        case .eastertide: return "Eastertide hymns"
        case .ascension: return "Ascension hymns"
        }
    }

    /// Season name shown in the drawer header.
    static func seasonName(_ day: SeasonDay) -> String {
        switch day.season {
        case .lent: return "Lent"
        case .holyWeek: return "Holy Week"
        case .goodFriday: return "Good Friday"
        case .holySaturday: return "Holy Saturday"
        case .easterWeek: return "Easter"
        case .eastertide: return "Eastertide"
        case .ascension: return "Ascension"
        }
    }
}

extension SeasonPresentation {
    /// Ascensiontide after Ascension Day has no intro but shows the 'after' scene (He ascended).
    var showsAfterState: Bool { introKey == nil && scene == .ascension }
}

extension SeasonSceneKind {
    /// True when the hero sky behind the status bar is dark (status icons go white).
    func hasDarkSky(introFlipped: Bool) -> Bool {
        switch self {
        case .road, .friday, .emmaus: return true
        case .tomb: return !introFlipped
        case .garden, .galilee, .ascension: return false
        }
    }
}
