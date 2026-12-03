import XCTest
@testable import IslandCore

final class SummaryLayoutTests: XCTestCase {
    func testCountsAndOrdering() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = IslandSnapshot(
            updatedAt: now,
            tasks: [
                task("later", status: .running, started: now.addingTimeInterval(-60)),
                task("earlier", status: .running, started: now.addingTimeInterval(-600)),
                task("today", status: .completed, finished: now.addingTimeInterval(-3600), read: false),
                task("old", status: .completed, finished: now.addingTimeInterval(-3 * 24 * 3600), read: true),
                task("bad", status: .failed, finished: now.addingTimeInterval(-7200), read: false)
            ],
            approvals: [approval("p", status: .pending), approval("done", status: .approved)]
        )
        let counts = IslandSummary.counts(in: snapshot, now: now, calendar: calendar)
        XCTAssertEqual(counts.active, 2)
        XCTAssertEqual(counts.awaitingApproval, 1)
        XCTAssertEqual(counts.completedToday, 1)
        XCTAssertEqual(counts.unreadCompleted, 2)
        XCTAssertEqual(IslandSummary.currentRunningTask(in: snapshot)?.id, "later")
        XCTAssertEqual(IslandSummary.running(in: snapshot).map(\.id), ["later", "earlier"])
        XCTAssertEqual(IslandSummary.history(in: snapshot).map(\.id), ["today", "bad", "old"])
        XCTAssertEqual(IslandSummary.pendingApprovals(in: snapshot).map(\.id), ["p"])
    }

    func testRelativeClock() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(RelativeClock.elapsed(from: now.addingTimeInterval(-30), to: now), "alle 1 min")
        XCTAssertEqual(RelativeClock.elapsed(from: now.addingTimeInterval(-90), to: now), "1 min")
        XCTAssertEqual(RelativeClock.elapsed(from: now.addingTimeInterval(-3720), to: now), "1 t 2 min")
        XCTAssertEqual(RelativeClock.elapsed(from: now.addingTimeInterval(-7200), to: now), "2 t")
        XCTAssertEqual(RelativeClock.elapsed(from: now.addingTimeInterval(-48 * 3600), to: now), "2 pv")
        XCTAssertEqual(RelativeClock.ago(from: now.addingTimeInterval(-30), to: now), "juuri nyt")
        XCTAssertEqual(RelativeClock.ago(from: now.addingTimeInterval(-120), to: now), "2 min sitten")
    }

    func testNotchAndExternalFrames() {
        let notch = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 32, hasNotch: true, expanded: false, hovering: false
        )
        XCTAssertEqual(notch.width, 336)
        XCTAssertEqual(notch.height, 44)
        XCTAssertEqual(notch.x, 588)
        XCTAssertEqual(notch.y, 918)

        let external = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 24, hasNotch: false, expanded: false, hovering: false
        )
        XCTAssertEqual(external.y, 908)
        XCTAssertEqual(external.height, 44)

        let open = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 32, hasNotch: true, expanded: true, hovering: true
        )
        XCTAssertEqual(open.width, 420)
        XCTAssertEqual(open.height, 580)
        XCTAssertEqual(open.x, 546)
        XCTAssertEqual(open.y, 382)

        let hover = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 32, hasNotch: true, expanded: false, hovering: true
        )
        XCTAssertEqual(hover.width, 360)
        XCTAssertEqual(hover.height, 50)

        let cramped = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 500, screenHeight: 400,
            menuBarHeight: 24, hasNotch: false, expanded: true, hovering: false
        )
        XCTAssertEqual(cramped.width, 420)
        XCTAssertEqual(cramped.height, 362)
        XCTAssertEqual(cramped.x, 40)
        XCTAssertEqual(cramped.y, 8)
    }

    func testSpringSettlesAndOvershoots() {
        var spring = DampedSpring(value: 0, stiffness: 280, damping: 26)
        var peak = 0.0
        for _ in 0..<240 {
            spring.step(toward: 100, dt: 1.0 / 120.0)
            peak = max(peak, spring.value)
        }
        XCTAssertEqual(spring.value, 100, accuracy: 0.5)
        XCTAssertEqual(spring.velocity, 0, accuracy: 1)
        XCTAssertGreaterThan(peak, 100)

        var rect = SpringRect(value: IslandRect(x: 0, y: 0, width: 10, height: 10))
        rect.setTarget(IslandRect(x: 10, y: 20, width: 30, height: 40))
        for _ in 0..<300 {
            _ = rect.step(dt: 1.0 / 120.0)
        }
        XCTAssertTrue(rect.settled())
    }
}
