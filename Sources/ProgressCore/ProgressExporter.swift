import Foundation

public struct ExportRequest: Codable {
    public let schema: String
    public let requestID: String
    public let requestedAt: Double
    public init(requestID: String, requestedAt: Double) {
        self.schema = "bookrename.progress-request/v1"
        self.requestID = requestID
        self.requestedAt = requestedAt
    }
}

public struct ListeningState: Codable {
    public let bookID: String
    public let relativePath: String
    public let positionSeconds: Double
    public let durationSeconds: Double
    public let finished: Bool
    public init(bookID: String, relativePath: String, positionSeconds: Double,
                durationSeconds: Double, finished: Bool) {
        self.bookID = bookID
        self.relativePath = relativePath
        self.positionSeconds = positionSeconds
        self.durationSeconds = durationSeconds
        self.finished = finished
    }
}

public struct ProgressEnvelope: Codable {
    public let schema: String
    public let appBundleID: String
    public let instanceID: String
    public let requestID: String
    public let capturedAt: Double
    public let book: ListeningState
}

public struct ProgressExporter {
    public enum ExportError: Error { case invalidRequest }
    public static let bundleID = "org.bookrename.progresslab"
    public let instanceID: String
    public init(instanceID: String) { self.instanceID = instanceID }

    public func respond(to request: ExportRequest, state: ListeningState,
                        now: Double, directory: URL) throws {
        guard request.schema == "bookrename.progress-request/v1",
              UUID(uuidString: request.requestID) != nil,
              request.requestedAt.isFinite, now.isFinite,
              request.requestedAt <= now + 2, now - request.requestedAt <= 10 else {
            throw ExportError.invalidRequest
        }
        let envelope = ProgressEnvelope(schema: "bookrename.progress/v1",
            appBundleID: Self.bundleID, instanceID: instanceID,
            requestID: request.requestID, capturedAt: now, book: state)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        try data.write(to: directory.appendingPathComponent("progress.json"), options: .atomic)
    }
}