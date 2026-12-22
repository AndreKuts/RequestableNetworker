import Foundation
import Networker
import Testing

struct SSLDelegateTests {
    private final class Sender: NSObject, URLAuthenticationChallengeSender {
        func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
        func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
        func cancel(_ challenge: URLAuthenticationChallenge) {}
    }

    @Test func missingServerTrustCancelsAuthentication() {
        let delegate = SSLDelegate { _ in
            Issue.record("Unexpected evaluation without a server trust.")
            return false
        }
        let challenge = makeChallenge(method: NSURLAuthenticationMethodServerTrust)
        var completions = [URLSession.AuthChallengeDisposition]()
        delegate.urlSession(.shared, didReceive: challenge) { disposition, credential in
            completions.append(disposition)
            #expect(credential == nil)
        }
        #expect(completions == [.cancelAuthenticationChallenge])
    }

    @Test func basicAuthenticationUsesDefaultHandlingImmediately() {
        let delegate = SSLDelegate { _ in
            Issue.record("Unexpected server trust evaluation.")
            return false
        }
        let challenge = makeChallenge(method: NSURLAuthenticationMethodHTTPBasic)
        var completions = [URLSession.AuthChallengeDisposition]()
        delegate.urlSession(.shared, didReceive: challenge) { disposition, credential in
            completions.append(disposition)
            #expect(credential == nil)
        }
        #expect(completions == [.performDefaultHandling])
    }

    private func makeChallenge(method: String) -> URLAuthenticationChallenge {
        let space = URLProtectionSpace(
            host: "api.example.com", port: 443, protocol: "https", realm: nil,
            authenticationMethod: method
        )
        return URLAuthenticationChallenge(
            protectionSpace: space, proposedCredential: nil, previousFailureCount: 0,
            failureResponse: nil, error: nil, sender: Sender()
        )
    }
}
