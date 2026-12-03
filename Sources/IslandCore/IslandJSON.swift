import Foundation

public struct IslandJSONError: Error, Equatable, CustomStringConvertible {
    public var message: String

    public var description: String { message }
}

public enum IslandJSON {
    public static func decode(_ data: Data) throws -> IslandSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = ISO8601Flex.parse(raw) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Päivämäärä ei ole kelvollinen: \(raw)"
                )
            }
            return date
        }
        do {
            return try decoder.decode(IslandSnapshot.self, from: data)
        } catch let error as IslandJSONError {
            throw error
        } catch {
            throw IslandJSONError(message: message(for: error))
        }
    }

    public static func encodeSnapshot(_ snapshot: IslandSnapshot, pretty: Bool = true) throws -> Data {
        let encoder = makeEncoder(pretty: pretty)
        do {
            return try encoder.encode(snapshot)
        } catch {
            throw IslandJSONError(message: "Tilaa ei voitu kirjoittaa.")
        }
    }

    public static func encodeWebhook(_ record: ApprovalRecord) throws -> Data {
        let payload = WebhookPayload(
            id: record.id,
            decision: record.decision,
            at: record.at,
            title: record.title
        )
        let encoder = makeEncoder(pretty: false)
        do {
            return try encoder.encode(payload)
        } catch {
            throw IslandJSONError(message: "Ilmoitusta ei voitu muodostaa.")
        }
    }

    public static func write(_ snapshot: IslandSnapshot, to url: URL) throws {
        var data = try encodeSnapshot(snapshot, pretty: true)
        data.append(Data("\n".utf8))
        try data.write(to: url, options: .atomic)
    }

    private static func makeEncoder(pretty: Bool) -> JSONEncoder {
        let encoder = JSONEncoder()
        var formatting: JSONEncoder.OutputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        if pretty {
            formatting.insert(.prettyPrinted)
        }
        encoder.outputFormatting = formatting
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(ISO8601Flex.format(date))
        }
        return encoder
    }

    private static func message(for error: Error) -> String {
        let texts = collect(error)
        let markers = ["Tuntematon tila", "puuttuu", "Päivämäärä ei ole kelvollinen"]
        for text in texts {
            if markers.contains(where: { text.contains($0) }) {
                return text
            }
        }
        return "JSON ei ole kelvollinen."
    }

    private static func collect(_ error: Error) -> [String] {
        var texts = [String(describing: error)]
        switch error {
        case let DecodingError.dataCorrupted(context),
             let DecodingError.keyNotFound(_, context),
             let DecodingError.typeMismatch(_, context),
             let DecodingError.valueNotFound(_, context):
            texts.append(context.debugDescription)
            if let underlying = context.underlyingError {
                texts.append(contentsOf: collect(underlying))
            }
        default:
            break
        }
        return texts
    }
}

struct WebhookPayload: Encodable {
    var id: String
    var decision: String
    var at: Date
    var title: String
}

struct FlexKey: CodingKey, Hashable {
    var stringValue: String
    var intValue: Int? { nil }

    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
    init(_ string: String) { self.stringValue = string }
}

struct FlexDecoder {
    let container: KeyedDecodingContainer<FlexKey>

    func optionalString(_ names: String...) throws -> String? {
        for name in names {
            if let value = try container.decodeIfPresent(String.self, forKey: FlexKey(name)) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }

    func requireString(_ names: String..., missing: String) throws -> String {
        if let value = try optionalString(names) {
            return value
        }
        throw DecodingError.dataCorrupted(.init(codingPath: container.codingPath, debugDescription: missing))
    }

    func optionalDate(_ names: String...) throws -> Date? {
        for name in names {
            if let value = try container.decodeIfPresent(Date.self, forKey: FlexKey(name)) {
                return value
            }
        }
        return nil
    }

    func optionalDouble(_ names: String...) throws -> Double? {
        for name in names {
            if let value = try container.decodeIfPresent(Double.self, forKey: FlexKey(name)) {
                return value
            }
        }
        return nil
    }

    func optionalBool(_ names: String...) throws -> Bool? {
        for name in names {
            if let value = try container.decodeIfPresent(Bool.self, forKey: FlexKey(name)) {
                return value
            }
        }
        return nil
    }

    private func optionalString(_ names: [String]) throws -> String? {
        for name in names {
            if let value = try container.decodeIfPresent(String.self, forKey: FlexKey(name)) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }
}

func firstWins<T: Identifiable>(_ items: [T]) -> [T] where T.ID == String {
    var seen = Set<String>()
    return items.filter { seen.insert($0.id).inserted }
}

func clampedProgress(_ value: Double?) -> Double? {
    guard let value, value.isFinite else { return nil }
    return min(1, max(0, value))
}

extension IslandTask {
    enum CodingKeys: String, CodingKey {
        case id, title, agent, status, progress, startedAt, finishedAt, summary, url, read
    }

    public init(from decoder: Decoder) throws {
        let flex = FlexDecoder(container: try decoder.container(keyedBy: FlexKey.self))
        id = try flex.requireString("id", missing: "Tehtävältä puuttuu id.")
        title = try flex.requireString("title", missing: "Tehtävältä puuttuu otsikko.")
        agent = try flex.requireString("agent", missing: "Tehtävältä puuttuu agentti.")
        let rawStatus = try flex.requireString("status", missing: "Tehtävältä puuttuu tila.")
        guard let parsed = TaskStatus.parse(rawStatus) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Tuntematon tila: \(rawStatus)")
            )
        }
        status = parsed
        progress = clampedProgress(try flex.optionalDouble("progress"))
        startedAt = try flex.optionalDate("startedAt", "started_at")
        finishedAt = try flex.optionalDate("finishedAt", "finished_at")
        summary = try flex.optionalString("summary")
        url = try flex.optionalString("url")
        read = try flex.optionalBool("read") ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(agent, forKey: .agent)
        try container.encode(status.rawValue, forKey: .status)
        try container.encodeIfPresent(progress, forKey: .progress)
        try container.encodeIfPresent(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(finishedAt, forKey: .finishedAt)
        try container.encodeIfPresent(summary, forKey: .summary)
        try container.encodeIfPresent(url, forKey: .url)
        if read {
            try container.encode(true, forKey: .read)
        }
    }
}

extension ApprovalRequest {
    enum CodingKeys: String, CodingKey {
        case id, title, agent, detail, requestedAt, status, actionUrl, openUrl
    }

    public init(from decoder: Decoder) throws {
        let flex = FlexDecoder(container: try decoder.container(keyedBy: FlexKey.self))
        id = try flex.requireString("id", missing: "Hyväksynnältä puuttuu id.")
        title = try flex.requireString("title", missing: "Hyväksynnältä puuttuu otsikko.")
        agent = try flex.requireString("agent", missing: "Hyväksynnältä puuttuu agentti.")
        detail = try flex.optionalString("detail")
        requestedAt = try flex.optionalDate("requestedAt", "requested_at")
        let rawStatus = try flex.requireString("status", missing: "Hyväksynnältä puuttuu tila.")
        guard let parsed = ApprovalStatus.parse(rawStatus) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Tuntematon tila: \(rawStatus)")
            )
        }
        status = parsed
        actionUrl = try flex.optionalString("actionUrl", "action_url")
        openUrl = try flex.optionalString("openUrl", "open_url")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(agent, forKey: .agent)
        try container.encodeIfPresent(detail, forKey: .detail)
        try container.encodeIfPresent(requestedAt, forKey: .requestedAt)
        try container.encode(status.rawValue, forKey: .status)
        try container.encodeIfPresent(actionUrl, forKey: .actionUrl)
        try container.encodeIfPresent(openUrl, forKey: .openUrl)
    }
}

extension IslandNotice {
    enum CodingKeys: String, CodingKey {
        case id, text, level
    }

    public init(from decoder: Decoder) throws {
        let flex = FlexDecoder(container: try decoder.container(keyedBy: FlexKey.self))
        id = try flex.requireString("id", missing: "Ilmoitukselta puuttuu id.")
        text = try flex.requireString("text", missing: "Ilmoitukselta puuttuu teksti.")
        if let raw = try flex.optionalString("level") {
            level = NoticeLevel.parse(raw) ?? .info
        } else {
            level = .info
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(level.rawValue, forKey: .level)
    }
}

extension IslandSnapshot {
    enum CodingKeys: String, CodingKey {
        case updatedAt, tasks, approvals, notices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: FlexKey.self)
        if let updated = try container.decodeIfPresent(Date.self, forKey: FlexKey("updatedAt")) {
            updatedAt = updated
        } else {
            updatedAt = try container.decodeIfPresent(Date.self, forKey: FlexKey("updated_at"))
        }
        let decodedTasks = try container.decodeIfPresent([IslandTask].self, forKey: FlexKey("tasks")) ?? []
        let decodedApprovals = try container.decodeIfPresent([ApprovalRequest].self, forKey: FlexKey("approvals")) ?? []
        let primaryNotices = try container.decodeIfPresent([IslandNotice].self, forKey: FlexKey("notices"))
        let aliasNotices = try container.decodeIfPresent([IslandNotice].self, forKey: FlexKey("notifications"))
        tasks = firstWins(decodedTasks)
        approvals = firstWins(decodedApprovals)
        notices = firstWins(primaryNotices ?? aliasNotices ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encode(tasks, forKey: .tasks)
        try container.encode(approvals, forKey: .approvals)
        if !notices.isEmpty {
            try container.encode(notices, forKey: .notices)
        }
    }
}
