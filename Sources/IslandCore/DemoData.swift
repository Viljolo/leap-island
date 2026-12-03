import Foundation

public enum DemoData {
    /// The running task the first-launch demo marks finished a few seconds after open.
    public static let completingTaskID = "demo-syote"

    public static func make(now: Date) -> IslandSnapshot {
        IslandSnapshot(
            updatedAt: now,
            tasks: [
                IslandTask(
                    id: "demo-katsaus",
                    title: "Eduskunnan viikkokatsauksen luonnos",
                    agent: "Grok",
                    status: .running,
                    progress: 0.62,
                    startedAt: now.addingTimeInterval(-18 * 60),
                    url: "https://example.com/leap/katsaus"
                ),
                IslandTask(
                    id: completingTaskID,
                    title: "Paikallisen syötteen tarkistus",
                    agent: "n8n",
                    status: .running,
                    progress: 0.34,
                    startedAt: now.addingTimeInterval(-4 * 60)
                ),
                IslandTask(
                    id: "demo-uutiset",
                    title: "Aamun uutiskooste",
                    agent: "Minuutti",
                    status: .completed,
                    startedAt: now.addingTimeInterval(-50 * 60),
                    finishedAt: now.addingTimeInterval(-25 * 60),
                    summary: "Kuusi juttua koottu. Ei kiireellisiä nostoja.",
                    read: false
                ),
                IslandTask(
                    id: "demo-kalenteri",
                    title: "Kalenterin ristiriidat tarkistettu",
                    agent: "Grok",
                    status: .completed,
                    startedAt: now.addingTimeInterval(-3 * 60 * 60),
                    finishedAt: now.addingTimeInterval(-2 * 60 * 60),
                    summary: "Ei päällekkäisiä varauksia tälle päivälle.",
                    read: true
                )
            ],
            approvals: [
                ApprovalRequest(
                    id: "demo-julkaisu",
                    title: "Julkaise ketju äänestystuloksista",
                    agent: "Minuutti",
                    detail: "Luonnos on valmis ja odottaa hyväksyntää.",
                    requestedAt: now.addingTimeInterval(-6 * 60),
                    status: .pending,
                    openUrl: "https://example.com/leap/julkaisu"
                ),
                ApprovalRequest(
                    id: "demo-muistutus",
                    title: "Lähetä muistutus yhteistyöpalaverista",
                    agent: "Grok",
                    detail: "Lyhyt viesti huomisesta palaverista on valmis lähtemään.",
                    requestedAt: now.addingTimeInterval(-40 * 60),
                    status: .pending
                )
            ]
        )
    }

    public static func completing(_ snapshot: IslandSnapshot, now: Date) -> IslandSnapshot {
        guard let index = snapshot.tasks.firstIndex(where: { $0.id == completingTaskID }) else {
            return snapshot
        }
        var updated = snapshot
        updated.tasks[index].status = .completed
        updated.tasks[index].progress = 1
        updated.tasks[index].finishedAt = now
        updated.tasks[index].read = false
        updated.tasks[index].summary = "Syöte vastasi ja tila on ajan tasalla."
        updated.updatedAt = now
        return updated
    }
}
