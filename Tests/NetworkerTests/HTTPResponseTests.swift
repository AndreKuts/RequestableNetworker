import Foundation
import Networker
import Testing

struct HTTPResponseTests {
    private struct Stub: NetworkerProtocol {
        let body: Data

        func response<Value>(for request: HTTPRequest<Value>) async throws -> HTTPResponse<Value> {
            let url = try #require(try request.urlRequest(relativeTo: base).url)
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return try HTTPResponse(data: body, http: http)
        }
    }

    @Test func protocolSupportsBothDecodedAndRawResponses() async throws {
        let item = Item(id: 42, name: "Tea")
        let bytes = try JSONEncoder().encode(item)
        let client: any NetworkerProtocol = Stub(body: bytes)
        let record: Item = try await client.send(.get("items/42"))
        #expect(record == item)
        #expect(try await client.data(for: base) == bytes)
    }

    @Test(arguments: [200, 201, 299])
    func successfulStatusesDecodeJSON(status: Int) throws {
        let item = Item(id: 1, name: "Tea")
        let result = try HTTPResponse<Item>(data: JSONEncoder().encode(item), http: response(status))
        #expect(result.value == item)
        #expect(result.statusCode == status)
    }

    @Test(arguments: [204, 205])
    func bodylessStatusesRejectEvenValidData(status: Int) {
        let body = Data("1".utf8)
        #expect(throws: DecodingError.self) { try HTTPResponse<Int>(data: body, http: response(status)) }
        #expect(throws: DecodingError.self) { try HTTPResponse<Data>(data: body, http: response(status)) }
    }

    @Test(arguments: [200, 204, 205, 299])
    func emptySuccessRequiresAnExplicitResponseType(status: Int) throws {
        let http = response(status)
        _ = try HTTPResponse<EmptyResponse>(data: Data(), http: http)
        #expect(try HTTPResponse<Data>(data: Data(), http: http).value.isEmpty)
        #expect(throws: DecodingError.self) { try HTTPResponse<Item>(data: Data(), http: http) }
    }

    @Test(arguments: ["null", "{}", " ", "invalid"])
    func nonemptyBodiesCannotBecomeEmptyResponses(body: String) {
        #expect(throws: DecodingError.self) {
            try HTTPResponse<EmptyResponse>(data: Data(body.utf8), http: response(200))
        }
        #expect(throws: DecodingError.self) {
            try HTTPResponse<Item>(data: Data(body.utf8), http: response(200))
        }
    }

    @Test(arguments: [199, 300, 401, 404, 500])
    func statusFailurePrecedesDecoding(status: Int) {
        let bytes = Data([1, 2, 3])
        #expect {
            try HTTPResponse<Item>(data: bytes, http: response(status))
        } throws: {
            guard case NetworkerError.statusCodeError(let code, let data, _) = $0 else { return false }
            return code == status && data == bytes
        }
        #expect {
            try HTTPResponse<EmptyResponse>(data: Data(), http: response(status))
        } throws: {
            guard case NetworkerError.statusCodeError(let code, let data, _) = $0 else { return false }
            return code == status && data == Data()
        }
    }

    @Test func errorDiagnosticsHidePayloadBytes() {
        func diagnostic(_ data: Data) -> String {
            var text = ""
            dump(NetworkerError.statusCodeError(422, data), to: &text)
            return text
        }
        let first = diagnostic(Data([1, 2, 3]))
        let same = first == diagnostic(Data([4, 5, 6]))
        #expect(same)
        #expect(first.contains("422"))
    }

    @Test func diagnosticsOmitHeadersValuesAndErrorBodies() {
        let marker = UUID().uuidString
        let http = HTTPURLResponse(
            url: base, statusCode: 200, httpVersion: nil, headerFields: ["X-Private": marker]
        )!
        let response = HTTPResponse(value: marker, http: http)
        let error = NetworkerError.statusCodeError(422, Data(marker.utf8))
        var text = ""
        dump(response, to: &text)
        let exposed = [
            text, String(describing: response), String(reflecting: response),
            String(describing: error), String(reflecting: error), error.localizedDescription,
        ].contains { $0.contains(marker) }
        #expect(!exposed)
    }

    private func response(_ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: base, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}
