import XCTest
@testable import IslandCore

final class BriefingTests: XCTestCase {
    func testDecodesDashboardSchemaAndBuildsSummary() throws {
        let json = """
        {
          "generated_at": "2026-12-04T07:35:00+02:00",
          "timezone": "Europe/Helsinki",
          "generated_at_label": "4.12.2026 klo 7.35, Europe/Helsinki",
          "limitations": ["Esimerkkirajoite."],
          "sources": ["Testilähde"],
          "projects": [
            {
              "id": "alpha",
              "name": "Alfa",
              "status": "odottaa_villea",
              "next_step": "Tarkista luonnos.",
              "owner_bot": "Testibotti",
              "updated_at_label": "3.12.2026",
              "notes": "",
              "links": [{"title": "Sivu", "href": "https://example.com/alfa"}]
            },
            {
              "id": "beta",
              "name": "Beeta",
              "status": "kaynnissa",
              "next_step": "Jatka työtä.",
              "owner_bot": "Toinen",
              "updated_at_label": "4.12.2026",
              "notes": "",
              "links": []
            },
            {
              "id": "gamma",
              "name": "Gamma",
              "status": "valmis",
              "next_step": "",
              "owner_bot": "Toinen",
              "updated_at_label": "1.12.2026",
              "notes": "",
              "links": []
            }
          ],
          "bots": [
            {
              "id": "bot-1",
              "name": "Testibotti",
              "purpose": "Testaa.",
              "currently": "Odottaa tarkistusta.",
              "last_activity_label": "3.12.2026"
            }
          ]
        }
        """.data(using: .utf8)!

        XCTAssertTrue(BriefingJSON.looksLikeBriefing(json))
        let briefing = try BriefingJSON.decode(json)
        XCTAssertEqual(briefing.generatedAtLabel, "4.12.2026 klo 7.35, Europe/Helsinki")
        XCTAssertNotNil(briefing.generatedAt)
        XCTAssertEqual(briefing.projects.count, 3)
        XCTAssertEqual(briefing.waitingOnYou.map(\.id), ["alpha"])
        XCTAssertEqual(briefing.running.map(\.id), ["beta"])
        XCTAssertEqual(briefing.projects[0].statusLabel, "Odottaa sinua")
        XCTAssertEqual(briefing.projects[0].links.first?.href, "https://example.com/alfa")
        XCTAssertEqual(briefing.headline, "Briiffi: 1 odottaa sinua")
        XCTAssertTrue(briefing.summary.contains("Alfa"))
        XCTAssertTrue(briefing.summary.contains("4.12.2026"))
        XCTAssertEqual(briefing.bots.first?.name, "Testibotti")
    }

    func testLooksLikeBriefingRejectsIslandState() {
        let state = """
        {"updatedAt":"2026-12-03T08:00:00Z","tasks":[],"approvals":[],"notices":[]}
        """.data(using: .utf8)!
        XCTAssertFalse(BriefingJSON.looksLikeBriefing(state))
    }

    func testNameJoin() {
        XCTAssertEqual(BriefingStatus.join([]), "")
        XCTAssertEqual(BriefingStatus.join(["A"]), "A")
        XCTAssertEqual(BriefingStatus.join(["A", "B"]), "A ja B")
        XCTAssertEqual(BriefingStatus.join(["A", "B", "C"]), "A, B ja C")
    }

    func testPinnedLayoutKeepsTopEdge() {
        let pinned = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 32, hasNotch: true, expanded: false, hovering: false,
            pinnedCenterX: 400, pinnedTopY: 800
        )
        XCTAssertEqual(pinned.width, 336)
        XCTAssertEqual(pinned.height, 44)
        XCTAssertEqual(pinned.x, 400 - 168, accuracy: 0.01)
        XCTAssertEqual(pinned.y, 800 - 44, accuracy: 0.01)

        let open = IslandLayout.frame(
            screenX: 0, screenY: 0, screenWidth: 1512, screenHeight: 982,
            menuBarHeight: 32, hasNotch: true, expanded: true, hovering: false,
            pinnedCenterX: 400, pinnedTopY: 800
        )
        XCTAssertEqual(open.y, 800 - 580, accuracy: 0.01)
        XCTAssertEqual(open.x + open.width / 2, 400, accuracy: 0.01)
    }
}
