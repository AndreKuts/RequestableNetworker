import Foundation

/// An ordered, in-memory multipart form for small fields and file uploads.
public struct MultipartForm: Sendable, CustomReflectable {
    let boundary = UUID().uuidString
    private var parts = Data()

    /// Creates an empty form with its own boundary.
    public init() {}

    /// Appends a UTF-8 field. Repeated names preserve their order.
    public mutating func addField(_ name: String, value: String) throws {
        try Self.validate(name)
        append("name=\"\(name)\"", contentType: nil, data: Data(value.utf8))
    }

    /// Appends a file using a plain filename without directory components.
    ///
    /// Invalid header characters throw `NetworkerError.invalidMultipartForm` before the form changes.
    public mutating func addFile(
        _ name: String,
        filename: String,
        contentType: String = "application/octet-stream",
        data: Data
    ) throws {
        try Self.validate(name)
        try Self.validate(filename)
        guard !filename.contains("/"), filename != ".", filename != "..",
            !contentType.isEmpty, contentType.utf8.allSatisfy({ (32...126).contains($0) })
        else { throw NetworkerError.invalidMultipartForm }
        append("name=\"\(name)\"; filename=\"\(filename)\"", contentType: contentType, data: data)
    }

    /// Hides field values, file metadata and contents from Swift reflection.
    public var customMirror: Mirror { Mirror(self, children: [:], displayStyle: .struct) }

    func encoded() throws -> Data {
        guard !parts.isEmpty else { throw NetworkerError.invalidMultipartForm }
        var result = parts
        result.append(contentsOf: "--\(boundary)--\r\n".utf8)
        return result
    }

    private static func validate(_ value: String) throws {
        guard !value.isEmpty, !value.contains("\""), !value.contains("\\"),
            value.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw NetworkerError.invalidMultipartForm }
    }

    private mutating func append(_ disposition: String, contentType: String?, data: Data) {
        parts.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; \(disposition)\r\n".utf8)
        if let contentType {
            parts.append(contentsOf: "Content-Type: \(contentType)\r\n".utf8)
        }
        parts.append(contentsOf: "\r\n".utf8)
        parts.append(data)
        parts.append(contentsOf: "\r\n".utf8)
    }
}
