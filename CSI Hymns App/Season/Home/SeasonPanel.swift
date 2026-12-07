import SwiftUI

/// Colours of the home panel under the hero (the mockup's ui-* themes). Fixed per day, not per app theme.
struct SeasonPanelColors {
    let background: Color
    let ink: Color
    let card: Color
    let cardBorder: Color
    let iconBackground: Color
    let icon: Color

    init(_ look: SeasonPanelLook) {
        let v: [UInt32]
        switch look {
        case .dark: v = [0xFF141017, 0xFFECE4EF, 0x09FFFFFF, 0x12FFFFFF, 0x2BA07AB5, 0xFFDCC2E8]
        case .light: v = [0xFFFBF7EF, 0xFF2A2230, 0xFFFFFFFF, 0xFFEEE2C8, 0xFFF6E8C8, 0xFF946510]
        case .dusk: v = [0xFF1D1420, 0xFFF3E6E0, 0x0AFFFFFF, 0x12FFFFFF, 0x26F0A07A, 0xFFF6C4A2]
        case .sky: v = [0xFFF4F8FC, 0xFF1D2836, 0xFFFFFFFF, 0xFFDCE8F4, 0xFFE1EEFA, 0xFF2D6AA6]
        case .sea: v = [0xFFF5F3EE, 0xFF22262D, 0xFFFFFFFF, 0xFFE4DFD2, 0xFFE3EBF2, 0xFF3B6488]
        }
        background = Color(argb: v[0]); ink = Color(argb: v[1]); card = Color(argb: v[2])
        cardBorder = Color(argb: v[3]); iconBackground = Color(argb: v[4]); icon = Color(argb: v[5])
    }
}

/// Title block, the three cards and the M.T. row under the hero. Never scrolls.
struct SeasonPanel: View {
    let presentation: SeasonPresentation
    let colors: SeasonPanelColors
    let onOpenHymns: () -> Void
    let onOpenKeerthanes: () -> Void
    let onOpenOrderOfService: () -> Void
    let onOpenMtHymns: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            titleBlock
            HStack(spacing: 8) {
                card(.book, "Hymns", "CSI hymn book", onOpenHymns)
                card(.note, "Keerthane", "ಕೀರ್ತನೆಗಳು", onOpenKeerthanes)
                card(.order, "Order", presentation.order, onOpenOrderOfService)
            }
            if let onOpenMtHymns { mtRow(onOpenMtHymns) }
        }
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .padding(.top, 14)
        .padding(.bottom, 16)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(presentation.small.uppercased())
                .font(.system(size: 9, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(colors.ink.opacity(0.7))
                .lineLimit(1)
            Text(presentation.title)
                .font(.system(size: 27, weight: .semibold, design: .serif))
                .foregroundStyle(colors.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(presentation.sub)
                .font(.system(size: 11))
                .foregroundStyle(colors.ink.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
    }

    private func iconTile(_ icon: SeasonCardIcon) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(colors.iconBackground)
            .frame(width: 32, height: 32)
            .overlay(SeasonStrokeIcon(paths: icon.paths, color: colors.icon, size: 19))
    }

    private func card(_ icon: SeasonCardIcon, _ label: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button {
            AppHaptics.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                iconTile(icon)
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(colors.ink)
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 10))
                    .foregroundStyle(colors.ink.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity)
            .padding(.leading, 6)
            .padding(.trailing, 6)
            .padding(.top, 10)
            .padding(.bottom, 9)
            .panelTile(colors)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label), \(sub)")
    }

    private func mtRow(_ action: @escaping () -> Void) -> some View {
        Button {
            AppHaptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                iconTile(.note)
                VStack(alignment: .leading, spacing: 0) {
                    Text("M.T. Hymns")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.ink)
                    Text("Mangalore tunes")
                        .font(.system(size: 10))
                        .foregroundStyle(colors.ink.opacity(0.7))
                }
                Spacer(minLength: 0)
                Text("›")
                    .font(.system(size: 18))
                    .foregroundStyle(colors.ink.opacity(0.55))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .panelTile(colors)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("M.T. Hymns, Mangalore tunes")
    }
}

private extension View {
    func panelTile(_ colors: SeasonPanelColors) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return background(shape.fill(colors.card))
            .overlay(shape.strokeBorder(colors.cardBorder, lineWidth: 1))
            .contentShape(shape)
    }
}
