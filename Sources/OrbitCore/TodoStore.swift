import Foundation

public enum TodoError: Error, LocalizedError, Equatable {
    case notFound(String)
    case ambiguous(String)
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let id): return "No todo matches id '\(id)'"
        case .ambiguous(let id): return "Id '\(id)' matches more than one todo; use more characters"
        case .invalid(let message): return message
        }
    }
}

/// The JSON file both the app and the MCP server read and write.
public final class TodoStore: @unchecked Sendable {
    public let fileURL: URL

    public init(fileURL: URL = TodoStore.defaultURL) {
        self.fileURL = fileURL
    }

    public static var defaultURL: URL {
        if let override = ProcessInfo.processInfo.environment["ORBIT_STORE_PATH"], !override.isEmpty {
            return URL(fileURLWithPath: override)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Orbit/orbit.json")
    }

    private struct File: Codable {
        var version = 1
        var todos: [Todo]
    }

    public func load() throws -> [Todo] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try Self.decoder.decode(File.self, from: data).todos
    }

    /// Read-modify-write under an exclusive flock, so the app and MCP server never drop each other's edits.
    @discardableResult
    public func mutate<T>(_ body: (inout [Todo]) throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let lockPath = fileURL.path + ".lock"
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { throw TodoError.invalid("Cannot open lock file \(lockPath)") }
        defer { close(fd) }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }

        var todos = try load()
        let original = todos
        let result = try body(&todos)
        if todos != original {
            try Self.encoder.encode(File(todos: todos)).write(to: fileURL, options: .atomic)
        }
        return result
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension Array where Element == Todo {
    /// Accepts a full UUID or any unique prefix of it (list output shows 8 characters).
    public func index(matching id: String) throws -> Int {
        let needle = id.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { throw TodoError.notFound(id) }
        let matches = indices.filter { self[$0].id.uuidString.lowercased().hasPrefix(needle) }
        guard let first = matches.first else { throw TodoError.notFound(id) }
        guard matches.count == 1 else { throw TodoError.ambiguous(id) }
        return first
    }
}
