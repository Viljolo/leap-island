import XCTest
@testable import IslandCore

final class JSONTests: XCTestCase {
    func testSampleFileDecodes() throws {
        let snapshot = try IslandJSON.decode(try Fixture.data("sample-state.json"))
        XCTAssertEqual(snapshot.tasks.map(\.id), ["katsaus", "syote", "uutiset", "vienti"])
        XCTAssertEqual(snapshot.tasks.first?.status, .running)
        XCTAssertEqual(snapshot.tasks.first?.progress, 0.625)
        XCTAssertEqual(snapshot.approvals.map(\.status), [.pending])
        XCTAssertEqual(snapshot.notices.map(\.text), ["Uusi muistio odottaa lukemista."])
        XCTAssertEqual(snapshot.tasks.first { $0.id == "uutiset" }?.read, false)
        XCTAssertEqual(snapshot.tasks.first { $0.id == "vienti" }?.status, .failed)
    }

    func testRoundTripPreservesFields() throws {
        let original = try IslandJSON.decode(try Fixture.data("sample-state.json"))
        let data = try IslandJSON.encodeSnapshot(original, pretty: true)
        let decoded = try IslandJSON.decode(data)
        XCTAssertEqual(decoded, original)
    }

    func testWriteRoundTrip() throws {
        let original = try IslandJSON.decode(try Fixture.data("sample-state.json"))
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("leap-island-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("state.json")
        try IslandJSON.write(original, to: url)
        let decoded = try IslandJSON.decode(try Data(contentsOf: url))
        XCTAssertEqual(decoded, original)
        try? FileManager.default.removeItem(at: directory)
    }

    func testMinimalObjectAndNullArrays() throws {
        let empty = try IslandJSON.decode(Data("{}\n".utf8))
        XCTAssertEqual(empty, .empty)
        let nulls = try IslandJSON.decode(Data("{\"tasks\":null,\"approvals\":null}".utf8))
        XCTAssertTrue(nulls.tasks.isEmpty)
        XCTAssertTrue(nulls.approvals.isEmpty)
    }

    func testInvalidJSON() {
        XCTAssertThrowsError(try IslandJSON.decode(Data("[]".utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("JSON ei ole kelvollinen"))
        }
        XCTAssertThrowsError(try IslandJSON.decode(Data("".utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("JSON ei ole kelvollinen"))
        }
    }

    func testStatusAliasesAndUnknownStatus() throws {
        let json = """
        {"tasks":[{"id":"a","title":"A","agent":"Grok","status":"in_progress"},{"id":"b","title":"B","agent":"n8n","status":"done"}],"approvals":[{"id":"c","title":"C","agent":"Minuutti","status":"waiting"}]}
        """
        let snapshot = try IslandJSON.decode(Data(json.utf8))
        XCTAssertEqual(snapshot.tasks.map(\.status), [.running, .completed])
        XCTAssertEqual(snapshot.approvals.first?.status, .pending)

        XCTAssertThrowsError(try IslandJSON.decode(Data(#"{"tasks":[{"id":"a","title":"A","agent":"Grok","status":"paused"}],"approvals":[]}"#.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("Tuntematon tila: paused"))
        }
    }

    func testSnakeCaseAndNotificationsAlias() throws {
        let json = """
        {"updated_at":"2026-12-03T10:00:00Z","tasks":[{"id":"a","title":"A","agent":"Grok","status":"running","started_at":"2026-12-03T09:00:00Z"}],"approvals":[{"id":"b","title":"B","agent":"Minuutti","status":"pending","action_url":"https://example.com/hook","open_url":"https://example.com/open","requested_at":"2026-12-03T09:30:00Z"}],"notifications":[{"id":"n","text":"Hei"}]}
        """
        let snapshot = try IslandJSON.decode(Data(json.utf8))
        XCTAssertNotNil(snapshot.updatedAt)
        XCTAssertNotNil(snapshot.tasks.first?.startedAt)
        XCTAssertEqual(snapshot.approvals.first?.actionUrl, "https://example.com/hook")
        XCTAssertEqual(snapshot.approvals.first?.openUrl, "https://example.com/open")
        XCTAssertEqual(snapshot.notices.first?.level, .info)
    }

    func testMissingFieldsAndDuplicateIDs() {
        XCTAssertThrowsError(try IslandJSON.decode(Data(#"{"tasks":[{"title":"A","agent":"Grok","status":"running"}],"approvals":[]}"#.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("Tehtävältä puuttuu id"))
        }
        let json = """
        {"tasks":[{"id":"a","title":"Ensimmäinen","agent":"Grok","status":"running"},{"id":"a","title":"Toinen","agent":"Grok","status":"completed"}],"approvals":[]}
        """
        let snapshot = try? IslandJSON.decode(Data(json.utf8))
        XCTAssertEqual(snapshot?.tasks.count, 1)
        XCTAssertEqual(snapshot?.tasks.first?.title, "Ensimmäinen")
        XCTAssertEqual(snapshot?.tasks.first?.read, false)
    }

    func testProgressIsClamped() throws {
        let json = """
        {"tasks":[{"id":"a","title":"A","agent":"Grok","status":"running","progress":1.4},{"id":"b","title":"B","agent":"Grok","status":"running","progress":-2},{"id":"c","title":"C","agent":"Grok","status":"running","progress":0.4}],"approvals":[]}
        """
        let snapshot = try IslandJSON.decode(Data(json.utf8))
        XCTAssertEqual(snapshot.tasks.map(\.progress), [1, 0, 0.4])
    }

    func testDates() throws {
        let plus = try Fixture.updated("2026-12-03T12:00:00+02:00")
        let zulu = try Fixture.updated("2026-12-03T10:00:00Z")
        XCTAssertEqual(plus.timeIntervalSince1970, zulu.timeIntervalSince1970, accuracy: 0.001)

        let fraction = try Fixture.updated("2026-12-03T10:00:00.5Z")
        XCTAssertEqual(fraction.timeIntervalSince(zulu), 0.5, accuracy: 0.001)

        var snapshot = IslandSnapshot.empty
        snapshot.updatedAt = zulu
        let encoded = String(decoding: try IslandJSON.encodeSnapshot(snapshot, pretty: false), as: UTF8.self)
        XCTAssertTrue(encoded.contains("2026-12-03T10:00:00Z"))

        XCTAssertThrowsError(try Fixture.updated("2026-12-03T10:00:00")) { error in
            XCTAssertTrue(String(describing: error).contains("Päivämäärä ei ole kelvollinen"))
        }
        XCTAssertThrowsError(try Fixture.updated("2026-13-03T10:00:00Z")) { error in
            XCTAssertTrue(String(describing: error).contains("Päivämäärä ei ole kelvollinen"))
        }
    }

    func testSchemaFileIsJSON() throws {
        let object = try JSONSerialization.jsonObject(with: try Fixture.data("state.schema.json"))
        XCTAssertNotNil(object as? [String: Any])
    }
}
