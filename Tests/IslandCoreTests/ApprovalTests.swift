import XCTest
@testable import IslandCore

final class ApprovalTests: XCTestCase {
    func testApproveUpdatesOnlyThatItemAndBuildsWebhook() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = IslandSnapshot(
            updatedAt: nil,
            tasks: [task("t", status: .running)],
            approvals: [
                approval("keep", status: .pending, title: "Säilytä"),
                approval("go", status: .pending, title: "Julkaise\tketju", actionUrl: "https://example.com/hook")
            ]
        )
        let outcome = try ApprovalHandler.decide(id: "go", decision: .approved, in: snapshot, at: now)
        XCTAssertEqual(outcome.snapshot.approvals.first { $0.id == "go" }?.status, .approved)
        XCTAssertEqual(outcome.snapshot.approvals.first { $0.id == "keep" }?.status, .pending)
        XCTAssertEqual(outcome.snapshot.tasks.count, 1)
        XCTAssertEqual(outcome.record.actionUrl, "https://example.com/hook")
        XCTAssertEqual(outcome.record.decision, "approved")

        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: outcome.webhookBody) as? [String: Any])
        XCTAssertEqual(body["id"] as? String, "go")
        XCTAssertEqual(body["decision"] as? String, "approved")
        XCTAssertEqual(body["title"] as? String, "Julkaise\tketju")
        XCTAssertEqual(body["at"] as? String, "2023-11-14T22:13:20Z")
        XCTAssertNil(body["actionUrl"])

        let parts = outcome.logLine.trimmingCharacters(in: .newlines).split(separator: "\t", omittingEmptySubsequences: false)
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(parts[1], "go")
        XCTAssertEqual(parts[2], "approved")
        XCTAssertFalse(parts[3].contains("\t"))
        XCTAssertTrue(outcome.logLine.hasSuffix("\n"))
    }

    func testRejectAndRefuses() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let pending = IslandSnapshot(updatedAt: nil, tasks: [], approvals: [approval("a", status: .pending, title: "Viesti")])
        let rejected = try? ApprovalHandler.decide(id: "a", decision: .rejected, in: pending, at: now)
        XCTAssertEqual(rejected?.snapshot.approvals.first?.status, .rejected)
        XCTAssertEqual(rejected?.record.decision, "rejected")

        XCTAssertThrowsError(try ApprovalHandler.decide(id: "missing", decision: .approved, in: pending, at: now)) { error in
            XCTAssertEqual(error as? ApprovalError, .notFound("missing"))
        }
        let approved = rejected?.snapshot ?? pending
        XCTAssertThrowsError(try ApprovalHandler.decide(id: "a", decision: .approved, in: approved, at: now)) { error in
            XCTAssertEqual(error as? ApprovalError, .notPending("a"))
        }
        XCTAssertThrowsError(try ApprovalHandler.decide(id: "a", decision: .pending, in: pending, at: now)) { error in
            XCTAssertEqual(error as? ApprovalError, .invalidDecision)
        }
    }

    func testMarkReadIsIdempotentAndIgnoresUnknownIDs() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = IslandSnapshot(
            updatedAt: nil,
            tasks: [task("a", status: .completed, read: false), task("b", status: .running)],
            approvals: []
        )
        let once = SnapshotEditor.markRead(id: "a", in: snapshot, at: now)
        XCTAssertEqual(once?.tasks.first { $0.id == "a" }?.read, true)
        XCTAssertEqual(once?.tasks.first { $0.id == "b" }?.read, false)
        XCTAssertEqual(once?.updatedAt, now)
        let twice = once.flatMap { SnapshotEditor.markRead(id: "a", in: $0, at: now.addingTimeInterval(5)) }
        XCTAssertEqual(twice?.tasks.first?.read, true)
        XCTAssertNil(SnapshotEditor.markRead(id: "missing", in: snapshot, at: now))
    }
}
