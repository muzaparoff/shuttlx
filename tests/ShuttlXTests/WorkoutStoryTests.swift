import XCTest
@testable import ShuttlXShared

final class WorkoutStoryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func seg(_ a: DetectedActivity, _ min: Double, at offset: Double = 0) -> ActivitySegment {
        ActivitySegment(activityType: a, startDate: t0.addingTimeInterval(offset * 60),
                        endDate: t0.addingTimeInterval((offset + min) * 60))
    }

    func testMostlyWalking() {
        let s = WorkoutStory.summary(duration: 32 * 60, segments: [seg(.walking, 24), seg(.running, 8, at: 24)],
                                     distanceKm: 2.4, unit: .km)
        XCTAssertEqual(s, "32 min, mostly walking (24 min), 2.40 km.")
    }
    func testMixedNoMajority() {
        let s = WorkoutStory.summary(duration: 32 * 60, segments: [seg(.walking, 18), seg(.running, 14, at: 18)],
                                     distanceKm: 2.4, unit: .km)
        XCTAssertEqual(s, "32 min, walking 18 min and running 14 min, 2.40 km.")
    }
    func testNoSegmentsNoDistance() {
        XCTAssertEqual(WorkoutStory.summary(duration: 45 * 60, segments: [], distanceKm: nil, unit: .km), "45 min.")
        XCTAssertEqual(WorkoutStory.summary(duration: 45 * 60, segments: [], distanceKm: 0, unit: .km), "45 min.")
    }
    func testMiles() {
        let s = WorkoutStory.summary(duration: 3900, segments: [seg(.running, 65)], distanceKm: 1.609344, unit: .mi)
        XCTAssertEqual(s, "1 h 05 min, all running, 1.00 mi.")
    }
    func testRestOnlyCountsTowardTotal() {
        // 10 walking of 30 total (20 rest): walking is 33 %, no "mostly".
        let s = WorkoutStory.summary(duration: 1800, segments: [seg(.walking, 10), seg(.stationary, 20, at: 10)],
                                     distanceKm: nil, unit: .km)
        XCTAssertEqual(s, "30 min, walking 10 min.")
    }
    func testImportedHealthSessionWithoutSegments() {
        XCTAssertEqual(WorkoutStory.summary(duration: 1500, segments: [], distanceKm: 3.2, unit: .km), "25 min, 3.20 km.")
    }
    func testVerdictAppendedOnlyByCaller() {
        XCTAssertEqual(WorkoutStory.verdict(percentUnder: 96), "Under your limit 96% of the time.")
    }
    func testNoBannedWords() {
        let all = WorkoutStory.summary(duration: 600, segments: [seg(.walking, 10)], distanceKm: 1, unit: .km)
            + WorkoutStory.verdict(percentUnder: 50)
        for w in ["good", "great", "recovered", "abnormal", "safe", "easy"] { XCTAssertFalse(all.lowercased().contains(w)) }
    }
}

final class ZoneTimeTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func s(_ sec: Double, _ bpm: Double) -> ZoneTime.Sample { .init(date: t0.addingTimeInterval(sec), bpm: bpm) }

    func testSplitsAt70And90() {
        // limit 100: 60 easy, 80 steady, 95 hard, each held 10 s; last held to the end.
        let r = ZoneTime.compute(samples: [s(0, 60), s(10, 80), s(20, 95)], limit: 100, start: t0, end: t0.addingTimeInterval(30))
        XCTAssertEqual(r, ZoneTime.Result(easy: 10, steady: 10, hard: 10))
        let edge = ZoneTime.compute(samples: [s(0, 70), s(10, 90)], limit: 100, start: t0, end: t0.addingTimeInterval(20))
        XCTAssertEqual(edge, ZoneTime.Result(easy: 0, steady: 10, hard: 10))
    }
    func testGapOverMaxCountsAsNoData() {
        let r = ZoneTime.compute(samples: [s(0, 60), s(120, 60)], limit: 100, start: t0, end: t0.addingTimeInterval(130))
        XCTAssertEqual(r?.easy, 10)   // 0->120 dropped, 120->end counted
    }
    func testOutsideRangeIgnoredAndNilCases() {
        XCTAssertNil(ZoneTime.compute(samples: [s(-50, 60), s(500, 60)], limit: 100, start: t0, end: t0.addingTimeInterval(100)))
        XCTAssertNil(ZoneTime.compute(samples: [s(0, 60)], limit: 0, start: t0, end: t0.addingTimeInterval(10)))
        XCTAssertNil(ZoneTime.compute(samples: [], limit: 100, start: t0, end: t0.addingTimeInterval(10)))
    }
}
