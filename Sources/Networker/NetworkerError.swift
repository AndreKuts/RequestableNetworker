import Foundation

/// Request and response validation failures. Transport and decoding errors propagate separately.
public enum NetworkerError: Error {
    /// A GET request supplied a body or an input stream.
    case getRequestWithBody

    /// The request modifier changed an automatic retry to a method other than GET.
    case invalidRetryMethod

    /// A request would send client-specific headers outside the configured HTTPS origin.
    case originMismatch

    /// A header has an invalid name, a control character or a case-insensitive duplicate.
    case invalidHeader

    /// A multipart form is empty or contains unsafe part metadata.
    case invalidMultipartForm

    /// The session returned a response without HTTP status information.
    case noResponse

    /// The final status was outside 200...299. Headers remain available when the body is omitted.
    /// Both headers and body may contain sensitive data.
    case statusCodeError(Int, Data?, headers: [String: String] = [:])

    /// Looks up an HTTP failure header without regard to case. Other errors return nil.
    public subscript(header name: String) -> String? {
        guard case .statusCodeError(_, _, let headers) = self else { return nil }
        return headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

extension NetworkerError: LocalizedError {
    /// Describes the failure without including URLs, header fields or payloads.
    public var errorDescription: String? {
        switch self {
        case .getRequestWithBody:
            "GET requests cannot have a body. Use query items instead."
        case .invalidRetryMethod:
            "An automatic retry must use GET."
        case .originMismatch:
            "The request host or port differs from the configured HTTPS origin."
        case .invalidHeader:
            "A request header is invalid or appears more than once."
        case .invalidMultipartForm:
            "The multipart form is empty or contains invalid field or file metadata."
        case .noResponse:
            "The response did not contain HTTP status information."
        case .statusCodeError(let code, _, _):
            "HTTP \(code) (\(HTTPURLResponse.localizedString(forStatusCode: code)))."
        }
    }
}

extension NetworkerError: CustomReflectable {
    /// Preserves the error case and status in Swift diagnostics while omitting headers and bytes.
    public var customMirror: Mirror {
        switch self {
        case .getRequestWithBody:
            Mirror(self, children: ["getRequestWithBody": ()], displayStyle: .enum)
        case .invalidRetryMethod:
            Mirror(self, children: ["invalidRetryMethod": ()], displayStyle: .enum)
        case .originMismatch:
            Mirror(self, children: ["originMismatch": ()], displayStyle: .enum)
        case .invalidHeader:
            Mirror(self, children: ["invalidHeader": ()], displayStyle: .enum)
        case .invalidMultipartForm:
            Mirror(self, children: ["invalidMultipartForm": ()], displayStyle: .enum)
        case .noResponse:
            Mirror(self, children: ["noResponse": ()], displayStyle: .enum)
        case .statusCodeError(let code, _, _):
            Mirror(self, children: ["statusCodeError": code], displayStyle: .enum)
        }
    }
}
