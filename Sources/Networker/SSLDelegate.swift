import Foundation

/// Handles server trust challenges and defers other authentication methods to the session.
public final class SSLDelegate: NSObject, URLSessionDelegate {
    private let isCertificateValid: @Sendable (SecTrust) -> Bool

    /// Requires both the supplied policy and the system trust checks to succeed.
    ///
    /// The policy runs on the session's delegate queue. Treat the trust as read-only.
    /// Returning true allows the system to evaluate the server's identity and certificate chain.
    public init(isCertificateValid: @escaping @Sendable (SecTrust) -> Bool) {
        self.isCertificateValid = isCertificateValid
    }

    /// Completes the challenge synchronously, cancelling authentication if the policy rejects the trust.
    public func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        guard let trust = space.serverTrust, isCertificateValid(trust) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}
