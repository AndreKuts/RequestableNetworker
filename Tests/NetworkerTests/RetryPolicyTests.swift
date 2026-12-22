import Foundation
import Networker
import Testing

#if os(macOS)
    @Suite(.timeLimit(.minutes(1)))
#endif
struct RetryPolicyTests {
    private actor Attempts {
        private(set) var count = 0

        func next() -> Int {
            count += 1
            return count
        }
    }

    private let policy = RetryPolicy(maxAttempts: 4, initialDelay: 1, maximumDelay: 3)

    @Test(arguments: [408, 429, 500, 502, 503, 504])
    func backoffStopsAtTheAttemptLimit(status: Int) {
        let response = http(status)
        #expect(policy.delay(after: 1, response: response) == 1)
        #expect(policy.delay(after: 2, response: response) == 2)
        #expect(policy.delay(after: 3, response: response) == 3)
        #expect(policy.delay(after: 4, response: response) == nil)
    }

    @Test(arguments: ["2", "Thu, 01 Jan 1970 00:00:02 GMT"])
    func retryAfterSetsAMinimumDelay(value: String) {
        let now = Date(timeIntervalSince1970: 0)
        let response = http(429, retryAfter: value)
        #expect(policy.delay(after: 1, response: response, now: now) == 2)
        #expect(policy.delay(after: 3, response: response, now: now) == 3)
    }

    @Test(arguments: ["4", "-1", "invalid", "1.5", "9999999999999999999999999"])
    func invalidOrExcessiveRetryAfterStopsRetries(value: String) {
        #expect(policy.delay(after: 1, response: http(503, retryAfter: value)) == nil)
    }

    @Test(arguments: [Double.infinity, .nan, -1, 4])
    func invalidDelaysDisableRetries(delay: Double) {
        let invalid = RetryPolicy(maxAttempts: 3, initialDelay: delay, maximumDelay: 3)
        #expect(invalid.delay(after: 1, response: http(503)) == nil)
    }

    @Test(arguments: ["timeout", "503"])
    func eachAttemptModifiesAFreshRequest(route: String) async throws {
        let attempts = Attempts()
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(),
            retryPolicy: .init(maxAttempts: 2, initialDelay: 0)
        ) { request in
            #expect(request.value(forHTTPHeaderField: "X-Name") == nil)
            let index = await attempts.next()
            var modified = request
            modified.setValue("attempt-\(index)", forHTTPHeaderField: "X-Name")
            if index == 1 { modified.url = base.appendingPathComponent(route) }
            return modified
        }
        let item = try await client.send(.get("200", as: Item.self))
        #expect(item.name == "attempt-2")
        #expect(await attempts.count == 2)
    }

    @Test(arguments: [HTTPMethod.post, .patch, .put, .delete])
    func writesAreNeverRetried(method: HTTPMethod) async {
        let attempts = Attempts()
        let client = Networker(baseURL: base, configuration: makeConfiguration(), retryPolicy: policy) {
            _ = await attempts.next()
            return $0
        }
        await #expect(throws: NetworkerError.self) {
            try await client.send(HTTPRequest<Item>("503", method: method))
        }
        #expect(await attempts.count == 1)
    }

    @Test(arguments: ["401", "invalid", "offline", "modifier", "503"])
    func defaultPolicyAndPermanentFailuresStopImmediately(route: String) async {
        let attempts = Attempts()
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(), retryPolicy: route == "503" ? .none : policy
        ) { request in
            _ = await attempts.next()
            if route == "modifier" { throw URLError(.timedOut) }
            return request
        }
        await #expect(throws: (any Error).self) { try await client.send(.get(route, as: Item.self)) }
        #expect(await attempts.count == 1)
    }

    @Test func finalFailurePreservesHTTPStatusAndLastAttemptHeaders() async {
        let attempts = Attempts()
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(),
            retryPolicy: .init(maxAttempts: 3, initialDelay: 0)
        ) { request in
            var updated = request
            updated.setValue(String(await attempts.next()), forHTTPHeaderField: "X-Attempt")
            return updated
        }
        await #expect { try await client.send(.get("503", as: Item.self)) } throws: {
            guard let error = $0 as? NetworkerError, case .statusCodeError(503, _, _) = error else {
                return false
            }
            return error[header: "X-Attempt"] == "3"
        }
        #expect(await attempts.count == 3)
    }

    @Test func cancellingWhilePreparingARetryStopsTheRequest() async throws {
        let attempts = Attempts()
        let (events, signal) = AsyncStream<Bool>.makeStream()
        let (gate, release) = AsyncStream<Bool>.makeStream()
        defer {
            signal.finish()
            release.finish()
        }
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(),
            retryPolicy: .init(maxAttempts: 3, initialDelay: 0)
        ) { request in
            if await attempts.next() == 2 {
                signal.yield(true)
                var wait = gate.makeAsyncIterator()
                _ = await wait.next()
            }
            return request
        }
        let task = Task { try await client.send(.get("503", as: Item.self)) }
        defer { task.cancel() }
        var iterator = events.makeAsyncIterator()
        let preparing = await iterator.next()
        try #require(preparing == true)
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await attempts.count == 2)
    }

    private func http(_ status: Int, retryAfter: String? = nil) -> HTTPURLResponse {
        HTTPURLResponse(
            url: base, statusCode: status, httpVersion: nil,
            headerFields: retryAfter.map { ["Retry-After": $0] }
        )!
    }
}
