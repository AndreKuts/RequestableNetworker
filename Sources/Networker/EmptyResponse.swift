import Foundation

/// Selects a successful response with a zero-byte body, such as HTTP 204.
public struct EmptyResponse: Decodable, Sendable {
    /// Creates the value returned for an empty body.
    public init() {}

    /// Rejects JSON values, including null and empty objects.
    ///
    /// The client handles the empty body before invoking a decoder.
    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "Expected an empty response body.")
        )
    }
}
