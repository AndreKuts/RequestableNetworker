import Foundation

/// A typed HTTPS operation. Paths are relative to the client's base URL.
public struct HTTPRequest<Response: Decodable & Sendable>: Sendable, CustomReflectable {
    private enum Target: Sendable {
        case absolute(URL)
        case path(String)
    }

    private let target: Target

    /// The HTTP method sent to the service.
    public let method: HTTPMethod

    /// Ordered query items. Duplicate names are preserved.
    public let query: [URLQueryItem]

    /// Request-specific header fields. Supply each name once, ignoring case.
    public let headers: [String: String]

    /// The encoded payload, if any.
    public let body: Data?

    /// Uses an HTTPS URL, resolving any relative reference against the URL's own base.
    public init(
        _ url: URL,
        method: HTTPMethod = .get,
        query: [URLQueryItem] = [],
        headers: [String: String] = [:],
        body: Data? = nil
    ) {
        target = .absolute(url.absoluteURL)
        self.method = method
        self.query = query
        self.headers = headers
        self.body = body
    }

    /// Creates a request for a path below the base URL. Pass query items separately.
    public init(
        _ path: String,
        method: HTTPMethod = .get,
        query: [URLQueryItem] = [],
        headers: [String: String] = [:],
        body: Data? = nil
    ) {
        target = .path(path)
        self.method = method
        self.query = query
        self.headers = headers
        self.body = body
    }

    /// Creates a GET request for a collection or resource.
    public static func get(
        _ path: String,
        query: [URLQueryItem] = [],
        headers: [String: String] = [:],
        as type: Response.Type = Response.self
    ) -> Self {
        Self(path, query: query, headers: headers)
    }

    /// Encodes a JSON body immediately. Encoding errors propagate before any network operation.
    public static func post(
        _ path: String,
        body: some Encodable,
        headers: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        as type: Response.Type = Response.self
    ) throws -> Self {
        try json(path, method: .post, body: body, headers: headers, encoder: encoder)
    }

    /// Encodes a complete JSON representation for creation or replacement at the given path.
    public static func put(
        _ path: String,
        body: some Encodable,
        headers: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        as type: Response.Type = Response.self
    ) throws -> Self {
        try json(path, method: .put, body: body, headers: headers, encoder: encoder)
    }

    /// Encodes a partial update. Supply the patch media type in the headers if the service requires one.
    public static func patch(
        _ path: String,
        body: some Encodable,
        headers: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        as type: Response.Type = Response.self
    ) throws -> Self {
        try json(path, method: .patch, body: body, headers: headers, encoder: encoder)
    }

    /// Encodes JSON with the specified method. GET fails before encoding.
    public static func json(
        _ path: String,
        method: HTTPMethod,
        body: some Encodable,
        headers: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        as type: Response.Type = Response.self
    ) throws -> Self {
        guard method != .get else { throw NetworkerError.getRequestWithBody }
        var fields = headers
        if !fields.keys.contains(where: { $0.caseInsensitiveCompare("Content-Type") == .orderedSame }) {
            fields["Content-Type"] = "application/json"
        }
        return Self(path, method: method, headers: fields, body: try encoder.encode(body))
    }

    /// Creates a multipart upload with a matching content type and body boundary.
    public static func post(
        _ path: String,
        multipart form: MultipartForm,
        headers: [String: String] = [:],
        as type: Response.Type = Response.self
    ) throws -> Self {
        let contentTypes = headers.keys.filter { $0.caseInsensitiveCompare("Content-Type") == .orderedSame }
        guard contentTypes.count <= 1 else { throw NetworkerError.invalidHeader }
        var fields = headers
        if let name = contentTypes.first { fields.removeValue(forKey: name) }
        fields["Content-Type"] = "multipart/form-data; boundary=\(form.boundary)"
        return Self(path, method: .post, headers: fields, body: try form.encoded())
    }

    /// Builds a request and restricts its HTTPS origin to the base URL when supplied.
    /// A GET with a body throws `NetworkerError.getRequestWithBody`, even for empty data.
    public func urlRequest(relativeTo baseURL: URL? = nil) throws -> URLRequest {
        var url: URL
        switch target {
        case .absolute(let destination):
            url = destination
        case .path(let path):
            guard let baseURL, !path.hasPrefix("//"), !path.contains("://"),
                !path.contains("?"), !path.contains("#"), !path.contains("\\"),
                !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
            else { throw URLError(.badURL) }
            url = path.isEmpty ? baseURL : baseURL.appendingPathComponent(path)
        }
        if !query.isEmpty {
            guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
                throw URLError(.badURL)
            }
            var added = URLComponents()
            added.queryItems = query
            let suffix = added.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B") ?? ""
            let prefix = parts.percentEncodedQuery ?? ""
            parts.percentEncodedQuery = prefix.isEmpty ? suffix : prefix + "&" + suffix
            guard let destination = parts.url else { throw URLError(.badURL) }
            url = destination
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.httpMethod = method.rawValue
        request.httpBody = body
        try request.validate(relativeTo: baseURL)
        var names: Set<String> = []
        for (name, value) in headers {
            guard !name.isEmpty, name.utf8.allSatisfy(Self.isTokenByte),
                names.insert(name.lowercased()).inserted,
                value.utf8.allSatisfy({ $0 == 9 || ($0 >= 32 && $0 != 127) })
            else { throw NetworkerError.invalidHeader }
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }

    /// Hides the destination, fields and payload from Swift diagnostics.
    public var customMirror: Mirror {
        Mirror(self, children: ["method": method.rawValue], displayStyle: .struct)
    }

    private static func isTokenByte(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
            || "!#$%&'*+-.^`|~".utf8.contains(byte)
    }
}

extension HTTPRequest where Response == EmptyResponse {
    /// Deletes a resource whose successful response has zero bytes.
    public static func delete(_ path: String, headers: [String: String] = [:]) -> Self {
        Self(path, method: .delete, headers: headers)
    }
}
