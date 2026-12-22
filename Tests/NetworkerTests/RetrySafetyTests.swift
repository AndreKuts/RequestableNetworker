import Foundation
import Networker
import Testing

#if os(macOS)
    @Suite(.timeLimit(.minutes(1)))
#endif
struct RetrySafetyTests {
    private enum Failure: Equatable {
        case status(Int)
        case timeout
        case invalidMethod
    }

    private final class Fixture: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func stopLoading() {}

        override func startLoading() {
            let url = request.url!
            let run = url.deletingLastPathComponent().lastPathComponent
            NotificationCenter.default.post(name: .init(run), object: request.httpMethod)
            let endpoint = url.lastPathComponent
            if endpoint == "timeout" {
                client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                return
            }
            let redirected = endpoint.hasPrefix("start-")
            let next = url.deletingLastPathComponent().appendingPathComponent(
                String(endpoint.dropFirst("start-".count)))
            let response = HTTPURLResponse(
                url: url, statusCode: redirected ? 302 : 503, httpVersion: nil,
                headerFields: redirected ? ["Location": next.absoluteString] : nil
            )!
            if redirected {
                client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: next), redirectResponse: response)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    private final class Rewrite: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            var changed = request
            if request.url?.lastPathComponent == "body" {
                changed.httpBody = Data([1])
            } else if request.url?.lastPathComponent != "read" {
                changed.httpMethod = "POST"
                changed.httpBody = Data("{}".utf8)
            }
            completionHandler(changed)
        }
    }

    private actor Counter {
        private var index = 0
        func next() -> Int {
            index += 1
            return index
        }
    }

    @Test(arguments: ["503", "timeout"])
    func redirectedWriteIsNotReplayed(route: String) async throws {
        let methods = try await record(
            "start-" + route, expecting: route == "timeout" ? .timeout : .status(503), delegate: Rewrite()
        )
        #expect(methods == ["GET", "POST"])
    }

    @Test func returningToGETAfterAWriteDoesNotRestoreRetries() async throws {
        let methods = try await record("start-start-read", delegate: Rewrite())
        #expect(methods == ["GET", "POST", "GET"])
    }

    @Test func redirectCannotAddABodyToGET() async throws {
        let methods = try await record("start-body", expecting: .status(302), delegate: Rewrite())
        #expect(methods == ["GET"])
    }

    @Test func retryModifierCannotTurnAReadIntoAWrite() async throws {
        let counter = Counter()
        let methods = try await record("503", expecting: .invalidMethod) { request in
            var changed = request
            if await counter.next() > 1 { changed.httpMethod = "POST" }
            return changed
        }
        #expect(methods == ["GET"])
    }

    @Test func retryRedirectCannotTurnAReadIntoAWrite() async throws {
        let counter = Counter()
        let methods = try await record("503", expecting: .status(302), delegate: Rewrite()) { request in
            var changed = request
            if await counter.next() > 1 {
                changed.url = request.url?.deletingLastPathComponent().appendingPathComponent("start-503")
            }
            return changed
        }
        #expect(methods == ["GET", "GET"])
    }

    @Test func redirectedReadStillRetries() async throws {
        let methods = try await record("start-503")
        #expect(methods == ["GET", "GET", "GET", "GET"])
    }

    @Test func unchangedReadStillRetries() async throws {
        let methods = try await record("503")
        #expect(methods == ["GET", "GET"])
    }

    @Test func disabledPolicyDoesNotReplayRedirectedWrite() async throws {
        let methods = try await record("start-503", delegate: Rewrite(), policy: .none)
        #expect(methods == ["GET", "POST"])
    }

    private func record(
        _ route: String, expecting failure: Failure = .status(503), delegate: URLSessionTaskDelegate? = nil,
        policy: RetryPolicy = .init(maxAttempts: 2, initialDelay: 0),
        modify: (@Sendable (URLRequest) async throws -> URLRequest)? = nil
    ) async throws -> [String] {
        let id = UUID().uuidString
        let url = URL(string: "https://api.example.com/\(id)/\(route)")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Fixture.self]
        let client = Networker(
            configuration: configuration, delegate: delegate, retryPolicy: policy, modifyRequest: modify
        )
        let (events, output) = AsyncStream<String>.makeStream()
        let center = NotificationCenter.default
        let observer = center.addObserver(forName: .init(id), object: nil, queue: nil) {
            if let method = $0.object as? String { output.yield(method) }
        }
        defer { center.removeObserver(observer) }
        do {
            _ = try await client.data(for: url)
            Issue.record("Expected the fixture request to fail.")
        } catch NetworkerError.statusCodeError(let code, _, _) {
            #expect(failure == .status(code))
        } catch NetworkerError.invalidRetryMethod {
            #expect(failure == .invalidMethod)
        } catch URLError.timedOut {
            #expect(failure == .timeout)
        }
        output.finish()
        var result: [String] = []
        for await method in events { result.append(method) }
        return result
    }
}
