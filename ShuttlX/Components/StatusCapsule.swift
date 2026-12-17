import SwiftUI

/// V1.1: outlined = status, filled = button. Zone word, interval step, gym state: colour at 18 % fill,
/// 1.5 pt stroke, rounded heavy. `text` is the colour of the letters (a darker variant in light mode,
/// for contrast); `color` draws the fill and the stroke.
struct StatusCapsule: View {
    let title: String
    let color: Color
    var textColor: Color? = nil
    var font: Font = ShuttlXFont.cardCaption

    var body: some View {
        Text(title)
            .font(font.weight(.heavy))
            .monospacedDigit()
            .foregroundStyle(textColor ?? color)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(color.opacity(0.18), in: Capsule())
            .overlay(Capsule().strokeBorder(color, lineWidth: 1.5))
    }
}

extension StatusCapsule {
    /// EASY pale green: fill, bars.
    static let easyColor = Color(red: 0.55, green: 0.85, blue: 0.62)

    /// EASY pale green, STEADY green, HARD orange. Never red. `title` overrides the word ("Easy 18 min").
    init(zoneWord: String, title: String? = nil, font: Font = ShuttlXFont.cardCaption) {
        let t = title ?? zoneWord
        switch zoneWord.uppercased() {
        case "HARD":
            self.init(title: t, color: .orange, textColor: ShuttlXColor.walkingText, font: font)
        case "STEADY":
            self.init(title: t, color: ShuttlXColor.ctaPrimary, textColor: ShuttlXColor.accentText, font: font)
        default:
            self.init(title: t, color: StatusCapsule.easyColor, textColor: ShuttlXColor.accentText, font: font)
        }
    }
}
