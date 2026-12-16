import Foundation

/// Time in EASY / STEADY / HARD for the session detail, from the session's heart-rate samples.
/// Same split as `HeartSafetySettings.zoneWord`: under 70 % of the limit, under 90 %, from 90 %.
/// The limit is TODAY's resolved limit (sessions store none), so the screen says "with your current limit".
/// Memory only: nothing is stored or sent.
public enum ZoneTime {
    public struct Sample: Equatable, Sendable {
        public let date: Date
        public let bpm: Double
        public init(date: Date, bpm: Double) { self.date = date; self.bpm = bpm }
    }

    public struct Result: Equatable, Sendable {
        public var easy: TimeInterval = 0
        public var steady: TimeInterval = 0
        public var hard: TimeInterval = 0
        public var total: TimeInterval { easy + steady + hard }
    }

    /// A sample counts until the next one (or the session end). A longer gap means no data: it is
    /// counted in no zone. Pause spans are not stored in a session, so paused time with samples still counts.
    public static let maxGap: TimeInterval = 60

    /// Nil without a positive limit or without any counted time.
    public static func compute(samples: [Sample], limit: Int, start: Date, end: Date) -> Result? {
        guard limit > 0, end > start else { return nil }
        let pts = samples.filter { $0.bpm.isFinite && $0.bpm > 0 && $0.date >= start && $0.date < end }
            .sorted { $0.date < $1.date }
        var r = Result()
        for (i, s) in pts.enumerated() {
            let next = i + 1 < pts.count ? pts[i + 1].date : end
            let dt = next.timeIntervalSince(s.date)
            guard dt > 0, dt <= maxGap else { continue }
            let ratio = s.bpm / Double(limit)
            if ratio < 0.7 { r.easy += dt } else if ratio < 0.9 { r.steady += dt } else { r.hard += dt }
        }
        return r.total > 0 ? r : nil
    }
}
