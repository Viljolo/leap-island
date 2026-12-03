import Foundation

public struct IslandDiff: Equatable, Sendable {
    public var newlyCompleted: [IslandTask]
    public var newlyFailed: [IslandTask]
    public var newApprovals: [ApprovalRequest]
    public var newNotices: [IslandNotice]

    public var isEmpty: Bool {
        newlyCompleted.isEmpty && newlyFailed.isEmpty && newApprovals.isEmpty && newNotices.isEmpty
    }

    public static let empty = IslandDiff(
        newlyCompleted: [],
        newlyFailed: [],
        newApprovals: [],
        newNotices: []
    )
}

public enum DiffDetector {
    /// Compares two snapshots. The first snapshot a session sees (`previous == nil`)
    /// never produces notifications, so a launch does not toast every old task.
    public static func diff(from previous: IslandSnapshot?, to next: IslandSnapshot) -> IslandDiff {
        guard let previous else { return .empty }

        var priorTasks: [String: IslandTask] = [:]
        for task in previous.tasks {
            priorTasks[task.id] = task
        }
        var priorApprovals: [String: ApprovalRequest] = [:]
        for approval in previous.approvals {
            priorApprovals[approval.id] = approval
        }
        let priorNotices = Set(previous.notices.map(\.id))

        var newlyCompleted: [IslandTask] = []
        var newlyFailed: [IslandTask] = []
        for task in next.tasks {
            let prior = priorTasks[task.id]
            if task.status == .completed, prior?.status != .completed {
                newlyCompleted.append(task)
            } else if task.status == .failed, prior?.status != .failed {
                newlyFailed.append(task)
            }
        }

        var newApprovals: [ApprovalRequest] = []
        for approval in next.approvals where approval.status == .pending {
            if priorApprovals[approval.id]?.status != .pending {
                newApprovals.append(approval)
            }
        }

        let newNotices = next.notices.filter { !priorNotices.contains($0.id) }
        return IslandDiff(
            newlyCompleted: newlyCompleted,
            newlyFailed: newlyFailed,
            newApprovals: newApprovals,
            newNotices: newNotices
        )
    }
}
