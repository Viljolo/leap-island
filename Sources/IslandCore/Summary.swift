import Foundation

public struct IslandCounts: Equatable, Sendable {
    public var active: Int
    public var awaitingApproval: Int
    public var completedToday: Int
    public var unreadCompleted: Int

    public init(active: Int, awaitingApproval: Int, completedToday: Int, unreadCompleted: Int) {
        self.active = active
        self.awaitingApproval = awaitingApproval
        self.completedToday = completedToday
        self.unreadCompleted = unreadCompleted
    }
}

public enum IslandSummary {
    public static func counts(in snapshot: IslandSnapshot, now: Date, calendar: Calendar) -> IslandCounts {
        let active = snapshot.tasks.filter { $0.status == .running }.count
        let awaiting = snapshot.approvals.filter { $0.status == .pending }.count
        let finished = snapshot.tasks.filter { $0.status == .completed || $0.status == .failed }
        let unread = finished.filter { !$0.read }.count
        let today = snapshot.tasks.filter { task in
            guard task.status == .completed, let finishedAt = task.finishedAt else { return false }
            return calendar.isDate(finishedAt, inSameDayAs: now)
        }.count
        return IslandCounts(
            active: active,
            awaitingApproval: awaiting,
            completedToday: today,
            unreadCompleted: unread
        )
    }

    public static func currentRunningTask(in snapshot: IslandSnapshot) -> IslandTask? {
        snapshot.tasks
            .filter { $0.status == .running }
            .max { lhs, rhs in
                let left = lhs.startedAt ?? .distantPast
                let right = rhs.startedAt ?? .distantPast
                if left == right { return lhs.id > rhs.id }
                return left < right
            }
    }

    public static func running(in snapshot: IslandSnapshot) -> [IslandTask] {
        snapshot.tasks
            .filter { $0.status == .running }
            .sorted { ($0.startedAt ?? .distantPast) > ($1.startedAt ?? .distantPast) }
    }

    public static func history(in snapshot: IslandSnapshot) -> [IslandTask] {
        snapshot.tasks
            .filter { $0.status == .completed || $0.status == .failed }
            .sorted { ($0.finishedAt ?? .distantPast) > ($1.finishedAt ?? .distantPast) }
    }

    public static func pendingApprovals(in snapshot: IslandSnapshot) -> [ApprovalRequest] {
        snapshot.approvals
            .filter { $0.status == .pending }
            .sorted { ($0.requestedAt ?? .distantPast) > ($1.requestedAt ?? .distantPast) }
    }
}

public enum RelativeClock {
    public static func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        if seconds < 60 { return "alle 1 min" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours < 48 {
            if remainder == 0 { return "\(hours) t" }
            return "\(hours) t \(remainder) min"
        }
        return "\(hours / 24) pv"
    }

    public static func ago(from date: Date, to now: Date) -> String {
        if now.timeIntervalSince(date) < 60 { return "juuri nyt" }
        return "\(elapsed(from: date, to: now)) sitten"
    }
}
