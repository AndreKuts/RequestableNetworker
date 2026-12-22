/// The HTTP method sent on the wire.
public enum HTTPMethod: String, Sendable {
    /// Retrieves a representation.
    case get = "GET"

    /// Submits data for processing.
    case post = "POST"

    /// Creates or replaces a resource.
    case put = "PUT"

    /// Applies a partial update.
    case patch = "PATCH"

    /// Requests removal of a resource.
    case delete = "DELETE"
}
