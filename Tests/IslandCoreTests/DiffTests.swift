import XCTest
@testable import IslandCore

final class DiffTests: XCTestCase {
    func testFirstSnapshotDoesNotNotify() {
        let snapshot = IslandSnapshot(
            updatedAt: nil,
            tasks: [task("a", status: .completed)],
            approvals: [approval("b", status: .pending)],
            notices: [IslandNotice(id: "n", text: "Hei")]
        )
        XCTAssertTrue(DiffDetector.diff(from: nil, to: snapshot).isEmpty)
    }

    func testNewlyCompletedAndNotAgain() {
        let running = IslandSnapshot(updatedAt: nil, tasks: [task("a", status: .running)], approvals: [])
        let done = IslandSnapshot(
            updatedAt: nil,
            tasks: [task("a", "Luonnos", status: .completed, finished: Date())],
            approvals: []
        )
        let first = DiffDetector.diff(from: running, to: done)
        XCTAssertEqual(first.newlyCompleted.map(\.id), ["a"])
        XCTAssertTrue(first.newlyFailed.isEmpty)

        let second = DiffDetector.diff(from: done, to: done)
        XCTAssertTrue(second.isEmpty)
    }

    func testCompletedTaskThatAppearsWithoutHavingBeenSeenNotifies() {
        let previous = IslandSnapshot(updatedAt: nil, tasks: [task("keep", status: .running)], approvals: [])
        let next = IslandSnapshot(
            updatedAt: nil,
            tasks: [task("keep", status: .running), task("fresh", status: .completed)],
            approvals: []
        )
        XCTAssertEqual(DiffDetector.diff(from: previous, to: next).newlyCompleted.map(\.id), ["fresh"])
    }

    func testSummaryOnlyChangeDoesNotNotify() {
        let previous = IslandSnapshot(updatedAt: nil, tasks: [task("a", status: .completed)], approvals: [])
        var next = previous
        next.tasks[0].summary = "Uusi yhteenveto"
        XCTAssertTrue(DiffDetector.diff(from: previous, to: next).isEmpty)
    }

    func testFailureTransition() {
        let previous = IslandSnapshot(updatedAt: nil, tasks: [task("a", status: .running)], approvals: [])
        let next = IslandSnapshot(updatedAt: nil, tasks: [task("a", status: .failed)], approvals: [])
        let diff = DiffDetector.diff(from: previous, to: next)
        XCTAssertEqual(diff.newlyFailed.map(\.id), ["a"])
        XCTAssertTrue(diff.newlyCompleted.isEmpty)
    }

    func testNewApprovalAndReopenedApproval() {
        let previous = IslandSnapshot(
            updatedAt: nil,
            tasks: [],
            approvals: [approval("old", status: .pending), approval("closed", status: .rejected)]
        )
        let next = IslandSnapshot(
            updatedAt: nil,
            tasks: [],
            approvals: [
                approval("old", status: .pending),
                approval("closed", status: .pending),
                approval("fresh", status: .pending)
            ]
        )
        let diff = DiffDetector.diff(from: previous, to: next)
        XCTAssertEqual(diff.newApprovals.map(\.id), ["closed", "fresh"])
    }

    func testApprovedItemIsNotANewApproval() {
        let previous = IslandSnapshot(updatedAt: nil, tasks: [], approvals: [])
        let next = IslandSnapshot(updatedAt: nil, tasks: [], approvals: [approval("a", status: .approved)])
        XCTAssertTrue(DiffDetector.diff(from: previous, to: next).newApprovals.isEmpty)
    }

    func testNewNotice() {
        let previous = IslandSnapshot(updatedAt: nil, tasks: [], approvals: [], notices: [IslandNotice(id: "a", text: "Vanha")])
        let next = IslandSnapshot(
            updatedAt: nil,
            tasks: [],
            approvals: [],
            notices: [IslandNotice(id: "a", text: "Vanha"), IslandNotice(id: "b", text: "Uusi")]
        )
        XCTAssertEqual(DiffDetector.diff(from: previous, to: next).newNotices.map(\.id), ["b"])
    }

    func testDemoTheatreCompletesOneTask() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let base = DemoData.make(now: now)
        XCTAssertTrue(DiffDetector.diff(from: nil, to: base).isEmpty)
        let finished = DemoData.completing(base, now: now.addingTimeInterval(5))
        let diff = DiffDetector.diff(from: base, to: finished)
        XCTAssertEqual(diff.newlyCompleted.map(\.id), [DemoData.completingTaskID])
        XCTAssertEqual(diff.newlyCompleted.first?.summary, "Syöte vastasi ja tila on ajan tasalla.")
        XCTAssertTrue(diff.newApprovals.isEmpty)
        XCTAssertTrue(base.approvals.allSatisfy { $0.actionUrl == nil })
        XCTAssertTrue(base.tasks.contains { $0.title == "Eduskunnan viikkokatsauksen luonnos" })
        XCTAssertEqual(IslandSummary.currentRunningTask(in: base)?.id, DemoData.completingTaskID)
    }
}
