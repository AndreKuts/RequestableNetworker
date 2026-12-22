import Foundation

/// Tracks the entire redirect chain of one URLSession task, including failed transfers.
final class HTTPSRedirectDelegate: NSObject, URLSessionTaskDelegate {
    private actor History {
        private(set) var allowsRetry = true

        func recordMethodChange() {
            allowsRetry = false
        }
    }

    private let history: History?
    private let isRetry: Bool

    var allowsRetry: Bool {
        get async { await history?.allowsRetry ?? true }
    }

    init(isRetry: Bool, canRetry: Bool) {
        self.isRetry = isRetry
        // Only the first attempt can both follow a write and have a retry pending.
        history = canRetry && !isRetry ? History() : nil
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard request.targetError == nil else {
            completionHandler(nil)
            return
        }

        let delegate = session.delegate as? URLSessionTaskDelegate
        if let redirect = delegate?.urlSession(
            _:task:willPerformHTTPRedirection:newRequest:completionHandler:)
        {
            redirect(session, task, response, request) { proposed in
                self.follow(proposed, completionHandler: completionHandler)
            }
        } else if let source = response.url, request.url?.sharesHTTPSOrigin(with: source) == true {
            follow(request, completionHandler: completionHandler)
        } else {
            completionHandler(nil)
        }
    }

    private func follow(
        _ request: URLRequest?,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard let request, request.targetError == nil, !request.hasGETBody else {
            completionHandler(nil)
            return
        }
        if request.isGET {
            completionHandler(request)
        } else if isRetry {
            completionHandler(nil)
        } else if let history {
            // Record before URLSession continues. A later redirect back to GET cannot undo a write.
            Task {
                await history.recordMethodChange()
                completionHandler(request)
            }
        } else {
            completionHandler(request)
        }
    }
}

private extension URL {
    func sharesHTTPSOrigin(with other: URL) -> Bool {
        scheme?.lowercased() == "https" && other.scheme?.lowercased() == "https"
            && host?.lowercased() == other.host?.lowercased() && (port ?? 443) == (other.port ?? 443)
    }
}

extension URLRequest {
    var isGET: Bool { httpMethod == HTTPMethod.get.rawValue }

    fileprivate var hasGETBody: Bool {
        isGET && (httpBody != nil || httpBodyStream != nil)
    }

    func validate(relativeTo baseURL: URL?) throws {
        if let targetError { throw targetError }
        if let baseURL, url?.sharesHTTPSOrigin(with: baseURL) != true {
            throw NetworkerError.originMismatch
        }
        if hasGETBody { throw NetworkerError.getRequestWithBody }
    }

    fileprivate var targetError: URLError? {
        guard let url, let scheme = url.scheme else { return URLError(.badURL) }
        guard scheme.lowercased() == "https" else { return URLError(.secureConnectionFailed) }
        guard let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else {
            return URLError(.badURL)
        }
        return nil
    }
}
