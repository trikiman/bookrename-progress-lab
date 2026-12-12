import Foundation
import XCTest
@testable import ProgressCore

final class ProgressCoreTests: XCTestCase {
    func testRequestCapturesCurrentStateAndWritesAtomicJSON() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let request = ExportRequest(requestID: UUID().uuidString, requestedAt: 1000)
        let state = ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav",
                                   positionSeconds: 12.5, durationSeconds: 60, finished: false)
        let exporter = ProgressExporter(instanceID: UUID().uuidString)
        try exporter.respond(to: request, state: state, now: 1001, directory: root)
        let data = try Data(contentsOf: root.appendingPathComponent("progress.json"))
        let result = try JSONDecoder().decode(ProgressEnvelope.self, from: data)
        XCTAssertEqual(result.schema, "bookrename.progress/v1")
        XCTAssertEqual(result.appBundleID, "org.bookrename.progresslab")
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertEqual(result.capturedAt, 1001)
        XCTAssertEqual(result.book.positionSeconds, 12.5)
        XCTAssertEqual(result.book.bookID, state.bookID)
        XCTAssertFalse(result.book.finished)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["progress.json"])
    }

    func testInvalidRequestsNeverOverwritePreviousResponse() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("progress.json")
        let sentinel = Data("previous-valid-response".utf8)
        try sentinel.write(to: output)
        let state = ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav",
                                   positionSeconds: 3, durationSeconds: 60, finished: false)
        let exporter = ProgressExporter(instanceID: UUID().uuidString)
        for request in [ExportRequest(requestID: "not-a-uuid", requestedAt: 1000),
                        ExportRequest(requestID: UUID().uuidString, requestedAt: 900),
                        ExportRequest(requestID: UUID().uuidString, requestedAt: 1100)] {
            XCTAssertThrowsError(try exporter.respond(to: request, state: state, now: 1001, directory: root))
            XCTAssertEqual(try Data(contentsOf: output), sentinel)
        }
    }
}
