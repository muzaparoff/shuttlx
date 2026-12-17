import SwiftUI
import ShuttlXShared

/// Trends > Heart rate zones (V1.1, B3): share of active time in EASY / STEADY / HARD, the same words and the same
/// 70 % / 90 % split as the watch and the session screen, at today's limit. Stored data only: each part's average
/// heart rate stands for its whole duration (the per-second readings live in Health and are read per session).
struct HRZoneChart: View {
    struct Share: Identifiable {
        let word: String          // "EASY" / "STEADY" / "HARD"
        let percentage: Double
        var id: String { word }
    }

    let shares: [Share]

    /// Nil without a limit or without a heart rate in any part. Never red.
    static func shares(sessions: [TrainingSession], limit: Int?) -> [Share]? {
        guard let limit, limit > 0 else { return nil }
        var easy = 0.0, steady = 0.0, hard = 0.0
        for s in sessions {
            let parts = s.displaySegments().filter { ($0.averageHeartRate ?? 0) > 0 && $0.duration > 0 }
            let timed: [(hr: Double, secs: TimeInterval)] = parts.isEmpty
                ? ((s.averageHeartRate ?? 0) > 0 && s.duration > 0 ? [(s.averageHeartRate ?? 0, s.duration)] : [])
                : parts.map { ($0.averageHeartRate ?? 0, $0.duration) }
            for p in timed {
                let ratio = p.hr / Double(limit)
                if ratio < 0.7 { easy += p.secs } else if ratio < 0.9 { steady += p.secs } else { hard += p.secs }
            }
        }
        let total = easy + steady + hard
        guard total > 0 else { return nil }
        return [Share(word: "EASY", percentage: easy / total * 100),
                Share(word: "STEADY", percentage: steady / total * 100),
                Share(word: "HARD", percentage: hard / total * 100)]
    }

    private func color(_ word: String) -> Color {
        switch word {
        case "HARD": return .orange
        case "STEADY": return ShuttlXColor.ctaPrimary
        default: return StatusCapsule.easyColor
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Time in each zone")
                .font(ShuttlXFont.cardTitle)
            Text("From each part's average heart rate, with your current limit")
                .font(ShuttlXFont.cardCaption)
                .foregroundStyle(ShuttlXColor.textSecondary)
            ForEach(shares) { s in
                HStack(spacing: 10) {
                    StatusCapsule(zoneWord: s.word)
                        .frame(width: 96, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(.tertiarySystemFill))
                            if s.percentage > 0 {
                                Capsule().fill(color(s.word))
                                    .frame(width: max(6, geo.size.width * s.percentage / 100))
                            }
                        }
                    }
                    .frame(height: 10)
                    Text(String(format: "%.0f%%", s.percentage))
                        .font(ShuttlXFont.cardCaption.monospacedDigit())
                        .foregroundStyle(ShuttlXColor.textSecondary)
                        .frame(width: 40, alignment: .trailing)
                }
                .accessibilityHidden(true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .timelineCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time in each zone, with your current limit. "
            + shares.map { "\($0.word.capitalized) \(String(format: "%.0f", $0.percentage)) percent" }.joined(separator: ", "))
    }
}
