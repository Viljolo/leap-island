import Foundation
import XCTest
@testable import IslandCore

enum Fixture {
    static func data(_ name: String, sourceFile: String = #filePath) throws -> Data {
        let root = URL(fileURLWithPath: sourceFile)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent(name))
    }

    static func updated(_ raw: String) throws -> Date {
        let json = "{\"updatedAt\":\"\(raw)\",\"tasks\":[],\"approvals\":[]}"
        let snapshot = try IslandJSON.decode(Data(json.utf8))
        guard let date = snapshot.updatedAt else {
            throw IslandJSONError(message: "updatedAt puuttuu")
        }
        return date
    }
}

func task(
    _ id: String,
    _ title: String = "Tehtävä",
    status: TaskStatus,
    started: Date? = nil,
    finished: Date? = nil,
    read: Bool = false
) -> IslandTask {
    IslandTask(
        id: id,
        title: title,
        agent: "Grok",
        status: status,
        startedAt: started,
        finishedAt: finished,
        summary: nil,
        read: read
    )
}

func approval(
    _ id: String,
    status: ApprovalStatus,
    title: String = "Hyväksyntä",
    actionUrl: String? = nil
) -> ApprovalRequest {
    ApprovalRequest(
        id: id,
        title: title,
        agent: "Minuutti",
        status: status,
        actionUrl: actionUrl
    )
}
