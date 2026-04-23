import Testing
import Foundation
import Combine
@testable import Networker

@Suite("Networker", .serialized)
struct NetworkerIntegrationTests {

    let networker: Networker
    let endpoint = Endpoint.root(url: URL(string: "https://api.example.com/items/1")!)

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        networker = Networker(session: URLSession(configuration: config))
    }

    private func httpResponse(status: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://api.example.com/items/1")!,
            statusCode: status, httpVersion: nil, headerFields: nil
        )!
    }

    // MARK: async/await

    @Test func asyncReturnsDecodedValueOn200() async throws {
        defer { MockURLProtocol.requestHandler = nil }
        let expected = Item(id: 1, name: "Alice")
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 200), try JSONEncoder().encode(expected)) }

        let result: Item = try await networker.getAsync(type: Item.self, requestable: MockRequest(endpoint: endpoint))
        #expect(result == expected)
    }

    @Test func asyncThrowsStatusCodeErrorOn404() async {
        defer { MockURLProtocol.requestHandler = nil }
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 404), Data()) }

        await #expect {
            try await self.networker.getAsync(type: Item.self, requestable: MockRequest(endpoint: self.endpoint))
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, _) = error else { return false }
            return code == 404
        }
    }

    @Test func asyncThrowsStatusCodeErrorOn500() async {
        defer { MockURLProtocol.requestHandler = nil }
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 500), Data()) }

        await #expect {
            try await self.networker.getAsync(type: Item.self, requestable: MockRequest(endpoint: self.endpoint))
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, _) = error else { return false }
            return code == 500
        }
    }

    @Test func asyncRequestCarriesCorrectHTTPMethod() async throws {
        defer { MockURLProtocol.requestHandler = nil }
        var capturedMethod: String?
        let expected = Item(id: 1, name: "Alice")
        MockURLProtocol.requestHandler = { request in
            capturedMethod = request.httpMethod
            return (self.httpResponse(status: 200), try JSONEncoder().encode(expected))
        }

        let _: Item = try await networker.getAsync(
            type: Item.self,
            requestable: MockRequest(endpoint: endpoint, method: .post)
        )
        #expect(capturedMethod == "POST")
    }

    // MARK: Combine

    @Test func publisherEmitsDecodedValueOn200() async throws {
        defer { MockURLProtocol.requestHandler = nil }
        let expected = Item(id: 1, name: "Alice")
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 200), try JSONEncoder().encode(expected)) }

        let result = try await awaitFirst(networker.getPublisher(type: Item.self, requestable: MockRequest(endpoint: endpoint)))
        #expect(result == expected)
    }

    @Test func publisherFailsWithStatusCodeErrorOn401() async {
        defer { MockURLProtocol.requestHandler = nil }
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 401), Data()) }

        await #expect {
            try await awaitFirst(self.networker.getPublisher(type: Item.self, requestable: MockRequest(endpoint: self.endpoint)))
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, _) = error else { return false }
            return code == 401
        }
    }

    @Test func publisherFailsWithStatusCodeErrorOn500() async {
        defer { MockURLProtocol.requestHandler = nil }
        MockURLProtocol.requestHandler = { _ in (self.httpResponse(status: 500), Data()) }

        await #expect {
            try await awaitFirst(self.networker.getPublisher(type: Item.self, requestable: MockRequest(endpoint: self.endpoint)))
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, _) = error else { return false }
            return code == 500
        }
    }
}
