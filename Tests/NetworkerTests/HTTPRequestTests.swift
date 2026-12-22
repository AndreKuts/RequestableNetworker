import Foundation
import Networker
import Testing

struct HTTPRequestTests {
    private struct Selection: Codable, Equatable {
        let productID: Int
    }

    @Test func pathRetainsBaseAndRepeatedQueryItems() throws {
        let query = [
            URLQueryItem(name: "q", value: "чай + tea & coffee"),
            URLQueryItem(name: "tag", value: "B"),
            URLQueryItem(name: "tag", value: "A"),
            URLQueryItem(name: "flag", value: nil),
        ]
        let request = HTTPRequest.get("shop/items", query: query, as: [Item].self)
        let encoded = try request.urlRequest(relativeTo: base)
        let url = try #require(encoded.url)
        #expect(url.path == "/v1/shop/items")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == query)
        #expect(url.absoluteString.contains("%2B"))
        #expect(encoded.httpMethod == "GET")
        #expect(encoded.httpBody == nil)
        #expect(encoded.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
    }

    @Test func appendingQueryPreservesExistingEscapes() throws {
        let url = try #require(URL(string: "https://api.example.com/items?original=%2f%2B"))
        let request = HTTPRequest<Item>(url, query: [.init(name: "id", value: "42")])
        #expect(try request.urlRequest().url?.absoluteString == url.absoluteString + "&id=42")
    }

    @Test func missingBaseFails() {
        #expect(throws: URLError.self) { try HTTPRequest<Item>("items").urlRequest() }
    }

    @Test(arguments: ["../private", "https://other.example.com", "//other.example.com", "p?q=1", "p#f"])
    func pathsCannotReplaceTheBaseOrContainQueries(path: String) {
        #expect(throws: URLError.self) { try HTTPRequest<Item>(path).urlRequest(relativeTo: base) }
    }

    @Test func emptyPathUsesBaseURL() throws {
        #expect(try HTTPRequest<Item>("").urlRequest(relativeTo: base).url == base)
    }

    @Test(arguments: [HTTPMethod.get, .post, .put, .patch, .delete])
    func methodReachesURLRequest(method: HTTPMethod) throws {
        let request = HTTPRequest<Item>(base, method: method)
        #expect(try request.urlRequest().httpMethod == method.rawValue)
    }

    @Test func jsonSetsContentTypeAndPreservesOtherFields() throws {
        let selection = Selection(productID: 42)
        let request = try HTTPRequest.post(
            "items", body: selection, headers: ["Accept": "json"], as: Item.self)
        let encoded = try request.urlRequest(relativeTo: base)
        #expect(encoded.httpMethod == "POST")
        #expect(encoded.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(encoded.value(forHTTPHeaderField: "Accept") == "json")
        let body = try #require(encoded.httpBody)
        #expect(try JSONDecoder().decode(Selection.self, from: body) == selection)
    }

    @Test func jsonRespectsEncoderAndExplicitContentType() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let request = try HTTPRequest<EmptyResponse>.json(
            "favorites",
            method: .patch,
            body: Selection(productID: 42),
            headers: ["content-type": "application/merge-patch+json"],
            encoder: encoder
        ).urlRequest(relativeTo: base)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/merge-patch+json")
        let body = try #require(request.httpBody)
        #expect(try JSONDecoder().decode([String: Int].self, from: body) == ["product_id": 42])
    }

    @Test func encodingFailsBeforeCreatingARequest() {
        #expect(throws: EncodingError.self) {
            try HTTPRequest<Item>.post("items", body: [Double.nan])
        }
        #expect(throws: EncodingError.self) {
            try HTTPRequest<Item>.put("items/42", body: [Double.nan])
        }
        #expect(throws: EncodingError.self) {
            try HTTPRequest<Item>.patch("items/42", body: [Double.nan])
        }
    }

    @Test func putEncodesAReplacementWithCustomHeaders() throws {
        let item = Item(id: 42, name: "Tea")
        let request = try HTTPRequest.put(
            "items/42", body: item, headers: ["If-Match": "v1"], as: Item.self)
        let encoded = try request.urlRequest(relativeTo: base)
        #expect(encoded.httpMethod == "PUT")
        #expect(encoded.value(forHTTPHeaderField: "If-Match") == "v1")
        #expect(encoded.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let bytes = try #require(encoded.httpBody)
        #expect(try JSONDecoder().decode(Item.self, from: bytes) == item)
    }

    @Test func patchPreservesTheEncoderAndMediaType() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let request: HTTPRequest<EmptyResponse> = try .patch(
            "items/42", body: Selection(productID: 73),
            headers: ["content-type": "application/merge-patch+json"], encoder: encoder)
        let encoded = try request.urlRequest(relativeTo: base)
        #expect(encoded.httpMethod == "PATCH")
        #expect(encoded.value(forHTTPHeaderField: "Content-Type") == "application/merge-patch+json")
        let bytes = try #require(encoded.httpBody)
        #expect(try JSONDecoder().decode([String: Int].self, from: bytes) == ["product_id": 73])
    }

    @Test func requestDiagnosticsOmitPrivateFields() throws {
        let marker = UUID().uuidString
        let destination = try #require(URL(string: "https://api.example.com/\(marker)?q=\(marker)"))
        let request = HTTPRequest<Item>(
            destination, method: .post, headers: ["X-Private": marker], body: Data(marker.utf8)
        )
        var details = ""
        dump(request, to: &details)
        let exposed = [String(describing: request), String(reflecting: request), details]
            .contains { $0.contains(marker) }
        #expect(!exposed)
    }

    @Test(arguments: [
        ["X-Name": "ok\r\nX-Added: 1"], ["Bad Name": "x"], ["": "x"], ["X-Name": "a", "x-name": "b"],
    ])
    func ambiguousOrMalformedHeadersFail(fields: [String: String]) {
        #expect(throws: NetworkerError.self) {
            try HTTPRequest<Item>(base, headers: fields).urlRequest()
        }
    }

    @Test func getDoesNotAcceptJSONOrRawBodies() {
        #expect(throws: NetworkerError.self) {
            try HTTPRequest<Item>.json("items", method: .get, body: ["id": 1])
        }
        for data in [Data(), Data([1])] {
            #expect(throws: NetworkerError.self) {
                try HTTPRequest<Item>(base, body: data).urlRequest()
            }
        }
    }

    @Test func relativeURLPreservesItsBaseWhenAddingQueryItems() throws {
        let root = try #require(URL(string: "https://api.example.com/v1/"))
        let url = try #require(URL(string: "items?tag=%2B", relativeTo: root))
        let original = try HTTPRequest<Item>(url).urlRequest(relativeTo: root)
        let query = [URLQueryItem(name: "tag", value: "a+b")]
        let result = try HTTPRequest<Item>(url, query: query).urlRequest(relativeTo: root)
        #expect(original.url?.absoluteString == "https://api.example.com/v1/items?tag=%2B")
        #expect(result.url?.absoluteString == "https://api.example.com/v1/items?tag=%2B&tag=a%2Bb")
    }

    @Test func relativeURLCannotBypassClientOrigin() throws {
        let root = try #require(URL(string: "https://cdn.example.com/"))
        let url = try #require(URL(string: "items", relativeTo: root))
        #expect(throws: NetworkerError.self) {
            try HTTPRequest<Item>(url, query: [.init(name: "q", value: "tea")]).urlRequest(relativeTo: base)
        }
    }
}
