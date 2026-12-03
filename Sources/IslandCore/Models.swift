import Foundation

public enum TaskStatus: String, Codable, Equatable, Sendable {
    case running
    case completed
    case failed

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let status = TaskStatus.parse(raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Tuntematon tila: \(raw)"
            )
        }
        self = status
    }

    public static func parse(_ raw: String) -> TaskStatus? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "running", "in_progress", "in-progress", "active", "working":
            return .running
        case "completed", "complete", "done", "success", "succeeded":
            return .completed
        case "failed", "failure", "error":
            return .failed
        default:
            return nil
        }
    }
}

public enum ApprovalStatus: String, Codable, Equatable, Sendable {
    case pending
    case approved
    case rejected

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let status = ApprovalStatus.parse(raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Tuntematon tila: \(raw)"
            )
        }
        self = status
    }

    public static func parse(_ raw: String) -> ApprovalStatus? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "pending", "waiting", "needs_approval", "approval":
            return .pending
        case "approved", "approve", "accepted":
            return .approved
        case "rejected", "reject", "denied", "declined":
            return .rejected
        default:
            return nil
        }
    }
}

public enum NoticeLevel: String, Codable, Equatable, Sendable {
    case info
    case success
    case warning

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = NoticeLevel.parse(raw) ?? .info
    }

    public static func parse(_ raw: String) -> NoticeLevel? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "info", "information":
            return .info
        case "success", "ok", "done":
            return .success
        case "warning", "warn", "error", "danger":
            return .warning
        default:
            return nil
        }
    }
}

public struct IslandTask: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var agent: String
    public var status: TaskStatus
    public var progress: Double?
    public var startedAt: Date?
    public var finishedAt: Date?
    public var summary: String?
    public var url: String?
    public var read: Bool

    public init(
        id: String,
        title: String,
        agent: String,
        status: TaskStatus,
        progress: Double? = nil,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        summary: String? = nil,
        url: String? = nil,
        read: Bool = false
    ) {
        self.id = id
        self.title = title
        self.agent = agent
        self.status = status
        self.progress = progress
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.summary = summary
        self.url = url
        self.read = read
    }
}

public struct ApprovalRequest: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var agent: String
    public var detail: String?
    public var requestedAt: Date?
    public var status: ApprovalStatus
    public var actionUrl: String?
    public var openUrl: String?

    public init(
        id: String,
        title: String,
        agent: String,
        detail: String? = nil,
        requestedAt: Date? = nil,
        status: ApprovalStatus,
        actionUrl: String? = nil,
        openUrl: String? = nil
    ) {
        self.id = id
        self.title = title
        self.agent = agent
        self.detail = detail
        self.requestedAt = requestedAt
        self.status = status
        self.actionUrl = actionUrl
        self.openUrl = openUrl
    }
}

public struct IslandNotice: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var text: String
    public var level: NoticeLevel

    public init(id: String, text: String, level: NoticeLevel = .info) {
        self.id = id
        self.text = text
        self.level = level
    }
}

public struct IslandSnapshot: Codable, Equatable, Sendable {
    public var updatedAt: Date?
    public var tasks: [IslandTask]
    public var approvals: [ApprovalRequest]
    public var notices: [IslandNotice]

    public init(
        updatedAt: Date?,
        tasks: [IslandTask],
        approvals: [ApprovalRequest],
        notices: [IslandNotice] = []
    ) {
        self.updatedAt = updatedAt
        self.tasks = tasks
        self.approvals = approvals
        self.notices = notices
    }

    public static let empty = IslandSnapshot(updatedAt: nil, tasks: [], approvals: [], notices: [])
}
