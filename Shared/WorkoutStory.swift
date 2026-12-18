import Foundation

/// One-line description of a finished workout for the top of session detail. Pure, describes only:
/// numbers and activity words, no judgement (see .claude/rules/wording.md). Every part the data
/// cannot support is left out.
public enum WorkoutStory {
    /// One activity counts as "mostly" at this share of the parts' total time or more.
    public static let majority = 0.6

    /// Stored part: "32 min, mostly walking (24 min), 2.4 km."
    /// `distanceKm` nil (or <= 0) leaves the distance out; the caller passes nil for gym / indoor sessions.
    public static func summary(duration: TimeInterval, segments: [ActivitySegment],
                               distanceKm: Double?, unit: DistanceUnit) -> String {
        var parts = [minutes(duration)]
        if let a = activityPhrase(segments) { parts.append(a) }
        if let d = distanceKm, d.isFinite, d > 0 { parts.append(FormattingUtils.formatDistance(d, unit: unit)) }
        return parts.joined(separator: ", ") + "."
    }

    /// Appended once the heart-rate readings are loaded and a limit is in force.
    public static func verdict(percentUnder: Int) -> String { "Under your limit \(percentUnder)% of the time." }

    /// The activity part alone ("mostly walking (24 min)"); nil without a moving part.
    /// The watch summary shows it under the ring (its time and distance sit above).
    public static func activityPhrase(_ segments: [ActivitySegment]) -> String? {
        var totals: [DetectedActivity: TimeInterval] = [:]
        for s in segments where s.endDate != nil && s.duration > 0 {
            let key: DetectedActivity = s.activityType == .unknown ? .stationary : s.activityType
            totals[key, default: 0] += s.duration
        }
        let all = totals.values.reduce(0, +)
        guard all > 0 else { return nil }
        // Rest is not listed as an activity; it only counts toward the total.
        let moving = totals.filter { $0.key != .stationary }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.rawValue < $1.key.rawValue }
        guard let top = moving.first else { return nil }
        if top.value / all >= 0.999 { return "all \(word(top.key))" }
        if top.value / all >= majority { return "mostly \(word(top.key)) (\(minutes(top.value)))" }
        let shown = moving.prefix(2).map { "\(word($0.key)) \(minutes($0.value))" }
        return shown.joined(separator: " and ")
    }

    static func word(_ a: DetectedActivity) -> String {
        switch a {
        case .running: return "running"
        case .walking: return "walking"
        case .cycling: return "cycling"
        case .stationary, .unknown: return "resting"
        }
    }

    /// "45 s" under a minute, "32 min", "1 h 05 min".
    public static func minutes(_ t: TimeInterval) -> String {
        guard t.isFinite, t > 0 else { return "0 min" }
        if t < 60 { return "\(Int(t)) s" }
        let m = Int((t / 60).rounded())
        return m >= 60 ? String(format: "%d h %02d min", m / 60, m % 60) : "\(m) min"
    }
}
