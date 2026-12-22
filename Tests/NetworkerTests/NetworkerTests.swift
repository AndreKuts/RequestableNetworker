import Foundation
import Networker
import Testing

#if os(macOS)
    @Suite(.timeLimit(.minutes(1)))
#endif
struct NetworkerTests {
    private final class RedirectDelegate: NSObject, URLSessionTaskDelegate {
        let destination: URL?

        init(destination: URL?) {
            self.destination = destination
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(destination.map { URLRequest(url: $0) })
        }
    }

    private let client = Networker(baseURL: base, configuration: makeConfiguration())

    @Test func responseIncludesFinalStatusAndHeaders() async throws {
        let response = try await client.response(for: .get("201", as: Item.self))
        #expect(response.statusCode == 201)
        #expect(response[header: "x-page"] == "2")
        #expect(response.value == Item(id: 1, name: "GET"))
    }

    @Test func rawBytesSkipJSONDecoding() async throws {
        let url = base.appendingPathComponent("bytes")
        let data = try await client.data(for: url)
        #expect(data == Data([0, 255, 42]))
        let response = try await client.response(for: .get("bytes", as: Data.self))
        #expect(response.value == data)
    }

    @Test func jsonPostUsesTheSelectedMethod() async throws {
        let result = try await client.send(.post("items", body: ["id": 1], as: Item.self))
        #expect(result.name == "POST")
    }

    @Test func deleteAcceptsEmptySuccess() async throws {
        try await client.send(.delete("204"))
    }

    @Test func customDecoderConvertsSnakeCase() async throws {
        struct Record: Decodable { let itemCount: Int }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let client = Networker(baseURL: base, configuration: makeConfiguration(), decoder: decoder)
        let result: Record = try await client.send(.get("snake"))
        #expect(result.itemCount == 7)
    }

    @Test func modifierCanReplaceHeaders() async throws {
        let client = Networker(baseURL: base, configuration: makeConfiguration()) { request in
            var changed = request
            changed.setValue("fresh", forHTTPHeaderField: "X-Name")
            return changed
        }
        let item = try await client.send(.get("item", headers: ["x-name": "old"], as: Item.self))
        #expect(item.name == "fresh")
    }

    @Test func invalidTargetFailsBeforeModifier() async throws {
        let client = Networker(
            configuration: makeConfiguration(),
            modifyRequest: { request in
                Issue.record("Modifier saw an insecure URL.")
                return request
            })
        let url = try #require(URL(string: "http://api.example.com/200"))
        await #expect { try await client.data(for: url) } throws: {
            ($0 as? URLError)?.code == .secureConnectionFailed
        }
    }

    @Test func modifiedRequestStillRequiresHTTPS() async {
        let client = Networker(baseURL: base, configuration: makeConfiguration()) { input in
            var request = input
            request.url = URL(string: "http://api.example.com/200")
            return request
        }
        await #expect { try await client.send(.get("item", as: Item.self)) } throws: {
            ($0 as? URLError)?.code == .secureConnectionFailed
        }
    }

    @Test(arguments: ["https:///items", "https://example@api.example.com/items"])
    func malformedTargetsFail(address: String) async throws {
        let url = try #require(URL(string: address))
        await #expect { try await client.data(for: url) } throws: { ($0 as? URLError)?.code == .badURL }
    }

    @Test(arguments: ["downgrade", "other-host", "other-port"])
    func unapprovedRedirectsReturnTheOriginalStatus(path: String) async {
        await #expect { try await client.send(.get(path, as: Item.self)) } throws: {
            guard case NetworkerError.statusCodeError(302, _, _) = $0 else { return false }
            return true
        }
    }

    @Test(arguments: ["redirect", "explicit-port"])
    func sameOriginRedirectsAreFollowed(path: String) async throws {
        let response = try await client.response(for: .get(path, as: Item.self))
        #expect(response.http.url?.lastPathComponent == "200")
    }

    @Test func delegateCanApproveAnotherHTTPSOrigin() async throws {
        let destination = try #require(URL(string: "https://cdn.example.com/7/200"))
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(),
            delegate: RedirectDelegate(destination: destination)
        )
        let result = try await client.send(.get("other-host", as: Item.self))
        #expect(result.id == 7)
    }

    @Test(arguments: [true, false])
    func delegateCanDeclineButCannotDowngrade(rewrite: Bool) async {
        let destination = rewrite ? URL(string: "http://api.example.com/200") : nil
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(),
            delegate: RedirectDelegate(destination: destination)
        )
        await #expect { try await client.send(.get("redirect", as: Item.self)) } throws: {
            guard case NetworkerError.statusCodeError(302, _, _) = $0 else { return false }
            return true
        }
    }

    @Test func backgroundConfigurationFailsBeforeTransport() async {
        let configuration = URLSessionConfiguration.background(withIdentifier: UUID().uuidString)
        let client = Networker(configuration: configuration)
        await #expect { try await client.data(for: base) } throws: {
            ($0 as? URLError)?.code == .unsupportedURL
        }
    }

    @Test func transportErrorsPropagate() async {
        await #expect { try await client.send(.get("offline", as: Item.self)) } throws: {
            ($0 as? URLError)?.code == .notConnectedToInternet
        }
    }

    @Test func nonHTTPResponseFails() async {
        await #expect { try await client.send(.get("non-http", as: Data.self)) } throws: {
            guard case NetworkerError.noResponse = $0 else { return false }
            return true
        }
    }

    @Test func errorBodiesCanBeOmitted() async {
        let client = Networker(baseURL: base, configuration: makeConfiguration(), includeErrorBody: false)
        await #expect { try await client.send(.get("403", as: Data.self)) } throws: {
            guard case NetworkerError.statusCodeError(403, nil, _) = $0 else { return false }
            return true
        }
    }

    @Test func concurrentRequestsReceiveTheirOwnResponses() async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for id in 1...32 {
                group.addTask { [client] in
                    let result = try await client.send(.get("\(id)/200", as: Item.self))
                    #expect(result.id == id)
                }
            }
            try await group.waitForAll()
        }
    }

    @Test func alreadyCancelledTaskSkipsModifier() async {
        let client = Networker(
            configuration: makeConfiguration(),
            modifyRequest: { request in
                Issue.record("A cancelled task invoked the modifier.")
                return request
            })
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.data(for: base)
        }
        await #expect { try await task.value } throws: { ($0 as? URLError)?.code == .cancelled }
    }

    @Test(arguments: [true, false])
    func cancellingInFlightStopsLoading(cancelAll: Bool) async throws {
        let url = base.appendingPathComponent("\(UUID())/wait")
        let (events, signal) = AsyncStream<String>.makeStream()
        let center = NotificationCenter.default
        let observer = center.addObserver(forName: .init(url.absoluteString), object: nil, queue: nil) {
            if let event = $0.object as? String { signal.yield(event) }
        }
        defer {
            center.removeObserver(observer)
            signal.finish()
        }
        var iterator = events.makeAsyncIterator()
        let task = Task { [client] in try await client.data(for: url) }
        defer { task.cancel() }
        let started = await iterator.next()
        try #require(started == "started")
        if cancelAll {
            await client.cancelAllRequests()
        } else {
            task.cancel()
        }
        await #expect { try await task.value } throws: { ($0 as? URLError)?.code == .cancelled }
        let stopped = await iterator.next()
        #expect(stopped == "stopped")
        let replacement = try await client.send(.get("2/200", as: Item.self))
        #expect(replacement.id == 2)
    }

    @Test(arguments: ["https://cdn.example.com/200", "https://api.example.com:8443/200"])
    func scopedClientRejectsOtherOriginsBeforeAddingHeaders(address: String) async throws {
        let client = Networker(baseURL: base, configuration: makeConfiguration()) { request in
            Issue.record("Unexpected modifier invocation.")
            return request
        }
        let url = try #require(URL(string: address))
        await #expect(throws: NetworkerError.self) { try await client.data(for: url) }
    }

    @Test func modifierCannotSendCredentialsToAnotherOrigin() async {
        let client = Networker(baseURL: base, configuration: makeConfiguration()) { request in
            var changed = request
            changed.url = URL(string: "https://cdn.example.com/200")
            return changed
        }
        await #expect(throws: NetworkerError.self) { try await client.data(for: base) }
    }

    @Test func clientDumpOmitsBaseURLQueryValues() {
        let marker = UUID().uuidString
        let url = URL(string: "https://api.example.com/v1?key=\(marker)")!
        var details = ""
        dump(Networker(baseURL: url, configuration: .ephemeral), to: &details)
        let exposed = details.contains(marker)
        #expect(!exposed)
    }

    @Test(arguments: [true, false])
    func modifierCannotAddABodyToGET(stream: Bool) async {
        let client = Networker(configuration: makeConfiguration()) { original in
            var changed = original
            if stream {
                changed.httpBodyStream = InputStream(data: Data([1]))
            } else {
                changed.httpBody = Data([1])
            }
            return changed
        }
        await #expect(throws: NetworkerError.self) { try await client.data(for: base) }
    }

    @Test func rateLimitHeadersSurviveAnOmittedErrorBody() async throws {
        let client = Networker(
            baseURL: base, configuration: makeConfiguration(), includeErrorBody: false,
            retryPolicy: .init(maxAttempts: 2, initialDelay: 0, maximumDelay: 1)
        )
        do {
            _ = try await client.send(.get("429", as: Item.self))
            Issue.record("Expected a rate limit error.")
        } catch let error as NetworkerError {
            guard case .statusCodeError(429, nil, _) = error else {
                Issue.record("Expected HTTP 429 without a body.")
                return
            }
            #expect(error[header: "retry-after"] == "60")
        }
    }
}
