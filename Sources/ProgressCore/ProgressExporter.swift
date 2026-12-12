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
    public enum ExportError: Error { case invalidRequest, invalidState }
    public static let bundleID = "org.bookrename.progresslab"
    public let instanceID: String
    public init(instanceID: String) { self.instanceID = instanceID }

    public func respond(to request: ExportRequest, state: ListeningState,
                        now: Double, directory: URL) throws {
        guard request.schema == "bookrename.progress-request/v1",
              Self.validUUID(request.requestID),
              request.requestedAt.isFinite, now.isFinite,
              request.requestedAt <= now + 2, now - request.requestedAt <= 10 else {
            throw ExportError.invalidRequest
        }
        let parts = state.relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard Self.validUUID(instanceID), Self.validUUID(state.bookID),
              !state.relativePath.isEmpty, state.relativePath.count <= 1024,
              !state.relativePath.contains("\\"), !state.relativePath.contains(":"),
              !state.relativePath.unicodeScalars.contains(where: { $0.value < 32 }),
              !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              state.positionSeconds.isFinite, state.durationSeconds.isFinite,
              state.durationSeconds > 0, state.positionSeconds >= 0,
              state.positionSeconds <= state.durationSeconds else {
            throw ExportError.invalidState
        }
        let envelope = ProgressEnvelope(schema: "bookrename.progress/v1",
            appBundleID: Self.bundleID, instanceID: instanceID,
            requestID: request.requestID, capturedAt: now, book: state)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        try data.write(to: directory.appendingPathComponent("progress.json"), options: .atomic)
    }

    private static func validUUID(_ value: String) -> Bool {
        guard value.count == 36, let uuid = UUID(uuidString: value) else { return false }
        return uuid.uuidString.lowercased() == value.lowercased()
    }
}