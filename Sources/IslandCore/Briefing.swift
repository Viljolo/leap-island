import Foundation

public struct BriefingLink: Equatable, Sendable, Identifiable {
    public var title: String
    public var href: String

    public var id: String { href + title }

    public init(title: String, href: String) {
        self.title = title
        self.href = href
    }
}

public struct BriefingProject: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var status: String
    public var nextStep: String
    public var ownerBot: String
    public var updatedAtLabel: String
    public var notes: String
    public var links: [BriefingLink]

    public var statusLabel: String {
        BriefingStatus.label(status)
    }

    public init(
        id: String,
        name: String,
        status: String,
        nextStep: String,
        ownerBot: String,
        updatedAtLabel: String,
        notes: String,
        links: [BriefingLink]
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.nextStep = nextStep
        self.ownerBot = ownerBot
        self.updatedAtLabel = updatedAtLabel
        self.notes = notes
        self.links = links
    }
}

public struct BriefingBot: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var purpose: String
    public var currently: String
    public var lastActivityLabel: String

    public init(id: String, name: String, purpose: String, currently: String, lastActivityLabel: String) {
        self.id = id
        self.name = name
        self.purpose = purpose
        self.currently = currently
        self.lastActivityLabel = lastActivityLabel
    }
}

public struct DailyBriefing: Equatable, Sendable {
    public var generatedAt: Date?
    public var generatedAtLabel: String
    public var timezone: String
    public var limitations: [String]
    public var sources: [String]
    public var projects: [BriefingProject]
    public var bots: [BriefingBot]

    public init(
        generatedAt: Date?,
        generatedAtLabel: String,
        timezone: String,
        limitations: [String],
        sources: [String],
        projects: [BriefingProject],
        bots: [BriefingBot]
    ) {
        self.generatedAt = generatedAt
        self.generatedAtLabel = generatedAtLabel
        self.timezone = timezone
        self.limitations = limitations
        self.sources = sources
        self.projects = projects
        self.bots = bots
    }

    public var waitingOnYou: [BriefingProject] {
        projects.filter { $0.status == BriefingStatus.waitingOnYou }
    }

    public var running: [BriefingProject] {
        projects.filter { $0.status == BriefingStatus.running }
    }

    /// Short line for the compact island pill.
    public var headline: String {
        let waiting = waitingOnYou.count
        let active = running.count
        if waiting > 0 {
            return "Briiffi: \(waiting) odottaa sinua"
        }
        if active > 0 {
            return "Briiffi: \(active) työn alla"
        }
        if generatedAtLabel.isEmpty {
            return "Päiväbriiffi"
        }
        return "Päiväbriiffi \(generatedAtLabel)"
    }

    /// A longer opening sentence for the expanded briefing tab.
    public var summary: String {
        var parts: [String] = []
        if !generatedAtLabel.isEmpty {
            parts.append("Päivitetty \(generatedAtLabel).")
        }
        let waiting = waitingOnYou
        if !waiting.isEmpty {
            let names = waiting.prefix(3).map(\.name)
            let listed = BriefingStatus.join(names)
            if waiting.count > 3 {
                parts.append("Sinua odottavat muun muassa \(listed) (yhteensä \(waiting)).")
            } else {
                parts.append("Sinua odottavat \(listed).")
            }
        }
        if !running.isEmpty {
            parts.append("Käynnissä \(running.count) projektia.")
        }
        if parts.isEmpty {
            return "Päiväbriiffi on ladattu, mutta avoimia tehtäviä ei ole."
        }
        return parts.joined(separator: " ")
    }
}

public enum BriefingStatus {
    public static let running = "kaynnissa"
    public static let waitingOnYou = "odottaa_villea"
    public static let waitingOther = "odottaa_muuta"
    public static let done = "valmis"
    public static let unknown = "ei_tietoa"

    public static func label(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case running: return "Käynnissä"
        case waitingOnYou: return "Odottaa sinua"
        case waitingOther: return "Odottaa muuta"
        case done: return "Valmis"
        case unknown: return "Ei tietoa"
        default: return raw.isEmpty ? "Ei tietoa" : raw
        }
    }

    public static func join(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) ja \(names[1])"
        default:
            let head = names.dropLast().joined(separator: ", ")
            return "\(head) ja \(names[names.count - 1])"
        }
    }
}

public enum BriefingJSON {
    public static func looksLikeBriefing(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return object["projects"] != nil && (object["generated_at"] != nil || object["generatedAt"] != nil)
    }

    public static func decode(_ data: Data) throws -> DailyBriefing {
        let object = try JSONSerialization.jsonObject(with: data)
        guard let root = object as? [String: Any] else {
            throw BriefingError.invalidRoot
        }
        let generatedAtLabel = string(root["generated_at_label"] ?? root["generatedAtLabel"])
        let timezone = string(root["timezone"])
        let generatedRaw = string(root["generated_at"] ?? root["generatedAt"])
        let generatedAt = ISO8601Flex.parse(generatedRaw)
        let limitations = stringArray(root["limitations"])
        let sources = stringArray(root["sources"])
        let projects = array(root["projects"]).compactMap(project(from:))
        let bots = array(root["bots"]).compactMap(bot(from:))
        return DailyBriefing(
            generatedAt: generatedAt,
            generatedAtLabel: generatedAtLabel,
            timezone: timezone,
            limitations: limitations,
            sources: sources,
            projects: projects,
            bots: bots
        )
    }

    private static func project(from value: Any) -> BriefingProject? {
        guard let object = value as? [String: Any] else { return nil }
        let id = string(object["id"])
        let name = string(object["name"])
        guard !id.isEmpty, !name.isEmpty else { return nil }
        let links = array(object["links"]).compactMap { item -> BriefingLink? in
            guard let link = item as? [String: Any] else { return nil }
            let href = string(link["href"])
            guard !href.isEmpty else { return nil }
            let title = string(link["title"])
            return BriefingLink(title: title.isEmpty ? href : title, href: href)
        }
        return BriefingProject(
            id: id,
            name: name,
            status: string(object["status"]),
            nextStep: string(object["next_step"] ?? object["nextStep"]),
            ownerBot: string(object["owner_bot"] ?? object["ownerBot"]),
            updatedAtLabel: string(object["updated_at_label"] ?? object["updatedAtLabel"]),
            notes: string(object["notes"]),
            links: links
        )
    }

    private static func bot(from value: Any) -> BriefingBot? {
        guard let object = value as? [String: Any] else { return nil }
        let id = string(object["id"])
        let name = string(object["name"])
        guard !id.isEmpty, !name.isEmpty else { return nil }
        return BriefingBot(
            id: id,
            name: name,
            purpose: string(object["purpose"]),
            currently: string(object["currently"]),
            lastActivityLabel: string(object["last_activity_label"] ?? object["lastActivityLabel"])
        )
    }

    private static func string(_ value: Any?) -> String {
        guard let value else { return "" }
        if let text = value as? String { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if value is NSNull { return "" }
        return String(describing: value)
    }

    private static func array(_ value: Any?) -> [Any] {
        value as? [Any] ?? []
    }

    private static func stringArray(_ value: Any?) -> [String] {
        array(value).compactMap { item in
            let text = string(item)
            return text.isEmpty ? nil : text
        }
    }
}

public enum BriefingError: Error, Equatable {
    case invalidRoot
}
