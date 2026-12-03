import Foundation

public struct ApprovalRecord: Equatable, Sendable {
    public var id: String
    public var decision: String
    public var at: Date
    public var title: String
    public var actionUrl: String?

    public init(id: String, decision: String, at: Date, title: String, actionUrl: String?) {
        self.id = id
        self.decision = decision
        self.at = at
        self.title = title
        self.actionUrl = actionUrl
    }
}

public struct ApprovalOutcome: Equatable, Sendable {
    public var snapshot: IslandSnapshot
    public var record: ApprovalRecord
    public var logLine: String
    public var webhookBody: Data

    public init(snapshot: IslandSnapshot, record: ApprovalRecord, logLine: String, webhookBody: Data) {
        self.snapshot = snapshot
        self.record = record
        self.logLine = logLine
        self.webhookBody = webhookBody
    }
}

public enum ApprovalError: Error, Equatable, CustomStringConvertible {
    case notFound(String)
    case notPending(String)
    case invalidDecision

    public var description: String {
        switch self {
        case .notFound(let id):
            return "Hyväksyntää ei löydy: \(id)"
        case .notPending(let id):
            return "Hyväksyntä ei ole enää odottamassa: \(id)"
        case .invalidDecision:
            return "Päätöksen pitää olla hyväksyntä tai hylkäys."
        }
    }
}

public enum ApprovalHandler {
    public static func decide(
        id: String,
        decision: ApprovalStatus,
        in snapshot: IslandSnapshot,
        at date: Date
    ) throws -> ApprovalOutcome {
        guard decision == .approved || decision == .rejected else {
            throw ApprovalError.invalidDecision
        }
        guard let index = snapshot.approvals.firstIndex(where: { $0.id == id }) else {
            throw ApprovalError.notFound(id)
        }
        guard snapshot.approvals[index].status == .pending else {
            throw ApprovalError.notPending(id)
        }

        var updated = snapshot
        updated.approvals[index].status = decision
        updated.updatedAt = date
        let item = updated.approvals[index]
        let record = ApprovalRecord(
            id: item.id,
            decision: decision.rawValue,
            at: date,
            title: item.title,
            actionUrl: item.actionUrl
        )
        return ApprovalOutcome(
            snapshot: updated,
            record: record,
            logLine: logLine(for: record),
            webhookBody: try IslandJSON.encodeWebhook(record)
        )
    }

    public static func logLine(for record: ApprovalRecord) -> String {
        let title = record.title
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return "\(ISO8601Flex.format(record.at))\t\(record.id)\t\(record.decision)\t\(title)\n"
    }
}

public enum SnapshotEditor {
    public static func markRead(id: String, in snapshot: IslandSnapshot, at date: Date) -> IslandSnapshot? {
        guard let index = snapshot.tasks.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = snapshot
        updated.tasks[index].read = true
        updated.updatedAt = date
        return updated
    }
}
