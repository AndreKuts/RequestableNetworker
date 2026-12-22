import Foundation

/// Executes typed HTTPS requests. Test doubles can supply a value and the response metadata.
public protocol NetworkerProtocol: Sendable {
    /// Returns the decoded value with the final HTTP response.
    func response<Value>(for request: HTTPRequest<Value>) async throws -> HTTPResponse<Value>
}

extension NetworkerProtocol {
    /// Returns the decoded value after HTTP validation.
    public func send<Value>(_ request: HTTPRequest<Value>) async throws -> Value {
        try await response(for: request).value
    }

    /// Completes after validating a successful zero-byte response.
    public func send(_ request: HTTPRequest<EmptyResponse>) async throws {
        _ = try await response(for: request)
    }

    /// Retrieves raw bytes without JSON decoding.
    public func data(for url: URL) async throws -> Data {
        try await send(HTTPRequest<Data>(url))
    }
}

/// A reusable async HTTPS client. Each instance owns one foreground session.
public final class Networker: NetworkerProtocol, CustomReflectable {
    private let session: URLSession?
    private let baseURL: URL?
    private let decoder: JSONDecoder
    private let includeErrorBody: Bool
    private let retryPolicy: RetryPolicy
    private let modifyRequest: (@Sendable (URLRequest) async throws -> URLRequest)?

    /// Omits the base URL, session and captured configuration from Swift diagnostics.
    public var customMirror: Mirror { Mirror(self, children: [:], displayStyle: .class) }

    /// Creates a client. Configure the decoder before use and supply a serial delegate queue or nil.
    ///
    /// The modifier runs before each attempt. Its output must use HTTPS. Retries must remain GET.
    /// Supplying a base URL limits initial and modified requests to that host and effective port.
    public init(
        baseURL: URL? = nil,
        configuration: URLSessionConfiguration = .default,
        delegate: URLSessionDelegate? = nil,
        delegateQueue: OperationQueue? = nil,
        decoder: JSONDecoder = JSONDecoder(),
        includeErrorBody: Bool = true,
        retryPolicy: RetryPolicy = .none,
        modifyRequest: (@Sendable (URLRequest) async throws -> URLRequest)? = nil
    ) {
        self.baseURL = baseURL
        self.decoder = decoder
        self.includeErrorBody = includeErrorBody
        self.retryPolicy = retryPolicy
        self.modifyRequest = modifyRequest
        // Background sessions follow redirects without consulting the delegate.
        if configuration.identifier == nil {
            session = URLSession(
                configuration: configuration, delegate: delegate, delegateQueue: delegateQueue)
        } else {
            session = nil
        }
    }

    /// Adds a synchronous certificate check to the system trust policy.
    public convenience init(baseURL: URL? = nil, isCertificateValid: @escaping @Sendable (SecTrust) -> Bool) {
        self.init(baseURL: baseURL, delegate: SSLDelegate(isCertificateValid: isCertificateValid))
    }

    deinit {
        session?.finishTasksAndInvalidate()
    }

    /// Requests cancellation of the current session tasks. The client remains usable.
    public func cancelAllRequests() async {
        guard let session else { return }
        for task in await session.allTasks {
            task.cancel()
        }
    }

    /// Validates a successful response before decoding JSON or returning raw bytes.
    ///
    /// Transport, modifier and decoding failures propagate. Unsuccessful statuses throw a
    /// ``NetworkerError``. Cancelling the caller stops in-flight loading or retry backoff.
    public func response<Value>(for request: HTTPRequest<Value>) async throws -> HTTPResponse<Value> {
        guard !Task.isCancelled else { throw URLError(.cancelled) }
        guard let session else { throw URLError(.unsupportedURL) }
        let original = try request.urlRequest(relativeTo: baseURL)
        let (data, http) = try await load(original, in: session)
        try Task.checkCancellation()
        return try HTTPResponse(data: data, http: http, decoder: decoder, includeErrorBody: includeErrorBody)
    }

    private func load(_ original: URLRequest, in session: URLSession) async throws -> (Data, HTTPURLResponse)
    {
        var attempt = 1
        while true {
            try Task.checkCancellation()
            let request = try await modifyRequest?(original) ?? original
            if modifyRequest != nil { try request.validate(relativeTo: baseURL) }
            try Task.checkCancellation()
            let isRetry = attempt > 1
            guard !isRetry || request.isGET else { throw NetworkerError.invalidRetryMethod }
            let canRetry = attempt < retryPolicy.maxAttempts && original.isGET && request.isGET
            let redirects = HTTPSRedirectDelegate(isRetry: isRetry, canRetry: canRetry)
            let delay: TimeInterval
            do {
                let (data, response) = try await session.data(for: request, delegate: redirects)
                guard let http = response as? HTTPURLResponse else { throw NetworkerError.noResponse }
                guard canRetry, let interval = retryPolicy.delay(after: attempt, response: http),
                    await redirects.allowsRetry
                else {
                    return (data, http)
                }
                delay = interval
            } catch let error as URLError {
                guard canRetry, let interval = retryPolicy.delay(after: attempt, error: error),
                    await redirects.allowsRetry
                else {
                    throw error
                }
                delay = interval
            }
            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            attempt += 1
        }
    }
}
