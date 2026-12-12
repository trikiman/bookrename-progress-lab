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

    func testInvalidStateCannotReplaceAValidResponse() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let request = ExportRequest(requestID: UUID().uuidString, requestedAt: 1000)
        let output = root.appendingPathComponent("progress.json")
        let sentinel = Data("keep-previous-response".utf8)
        let invalid = [
            ListeningState(bookID: "bad-id", relativePath: "Test/sample.wav", positionSeconds: 1, durationSeconds: 60, finished: false),
            ListeningState(bookID: UUID().uuidString, relativePath: "../outside.wav", positionSeconds: 1, durationSeconds: 60, finished: false),
            ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav", positionSeconds: -1, durationSeconds: 60, finished: false),
            ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav", positionSeconds: 61, durationSeconds: 60, finished: false),
            ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav", positionSeconds: 0, durationSeconds: 0, finished: false)
        ]
        for state in invalid {
            try sentinel.write(to: output)
            XCTAssertThrowsError(try ProgressExporter(instanceID: UUID().uuidString)
                .respond(to: request, state: state, now: 1001, directory: root))
            XCTAssertEqual(try Data(contentsOf: output), sentinel)
        }
        try sentinel.write(to: output)
        let valid = ListeningState(bookID: UUID().uuidString, relativePath: "Test/sample.wav",
                                   positionSeconds: 1, durationSeconds: 60, finished: false)
        XCTAssertThrowsError(try ProgressExporter(instanceID: "not-an-instance")
            .respond(to: request, state: valid, now: 1001, directory: root))
        XCTAssertEqual(try Data(contentsOf: output), sentinel)
    }
}
