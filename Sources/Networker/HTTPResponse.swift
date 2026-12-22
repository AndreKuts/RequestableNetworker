import Foundation

/// A successful response with the decoded value and the final HTTP metadata.
public struct HTTPResponse<Value: Decodable & Sendable>: Sendable, CustomReflectable {
    /// The decoded model, raw data or empty result.
    public let value: Value

    /// The Foundation response after redirects, including the URL and all response headers.
    public let http: HTTPURLResponse

    /// The final HTTP status.
    public var statusCode: Int { http.statusCode }

    /// Creates a response from a value and its HTTP metadata.
    public init(value: Value, http: HTTPURLResponse) {
        self.value = value
        self.http = http
    }

    /// Validates the HTTP status and decodes a JSON, raw data or empty response.
    ///
    /// Use this initializer in a test double to exercise the same decoding path as the client.
    public init(
        data: Data, http: HTTPURLResponse, decoder: JSONDecoder = JSONDecoder(), includeErrorBody: Bool = true
    ) throws {
        value = try Self.decode(data, response: http, decoder: decoder, includeErrorBody: includeErrorBody)
        self.http = http
    }

    /// Looks up a response header without regard to case.
    public subscript(header name: String) -> String? {
        http.value(forHTTPHeaderField: name)
    }

    /// Exposes only the status code in Swift diagnostics.
    public var customMirror: Mirror {
        Mirror(self, children: ["statusCode": statusCode], displayStyle: .struct)
    }

    private static func decode(
        _ data: Data, response: HTTPURLResponse, decoder: JSONDecoder, includeErrorBody: Bool
    ) throws -> Value {
        let code = response.statusCode
        guard (200..<300).contains(code) else {
            var headers: [String: String] = [:]
            for (key, value) in response.allHeaderFields {
                if let name = key as? String, let field = value as? String {
                    headers[name] = field
                }
            }
            throw NetworkerError.statusCodeError(code, includeErrorBody ? data : nil, headers: headers)
        }
        if !data.isEmpty, code == 204 || code == 205 {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "A bodyless HTTP status contained data.")
            )
        }
        if Value.self == Data.self, let bytes = data as? Value { return bytes }
        if data.isEmpty, Value.self == EmptyResponse.self, let empty = EmptyResponse() as? Value {
            return empty
        }
        return try decoder.decode(Value.self, from: data)
    }
}
