import Foundation
import Networker

let base = URL(string: "https://api.example.com/v1")!

struct Item: Codable, Equatable, Sendable {
    let id: Int
    let name: String
}

func makeConfiguration() -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 5
    configuration.protocolClasses = [MockURLProtocol.self]
    return configuration
}

// Route each response by URL so parallel tests never share a mutable handler.
private final class MockURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        switch url.lastPathComponent {
        case "wait":
            NotificationCenter.default.post(name: .init(url.absoluteString), object: "started")
            return
        case "timeout":
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        case "offline":
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        case "redirect", "downgrade", "other-host", "other-port", "explicit-port":
            let destination: URL
            switch url.lastPathComponent {
            case "downgrade": destination = URL(string: "http://api.example.com/200")!
            case "other-host": destination = URL(string: "https://cdn.example.com/200")!
            case "other-port": destination = URL(string: "https://api.example.com:8443/200")!
            case "explicit-port": destination = URL(string: "https://API.example.com:443/200")!
            default: destination = URL(string: "https://api.example.com/200")!
            }
            let response = HTTPURLResponse(
                url: url, statusCode: 302, httpVersion: nil,
                headerFields: ["Location": destination.absoluteString]
            )!
            client?.urlProtocol(
                self, wasRedirectedTo: URLRequest(url: destination), redirectResponse: response)
            // A declined redirect still needs a complete response from the transport.
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        default:
            break
        }

        let route = url.lastPathComponent
        if route == "non-http" {
            let response = URLResponse(
                url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let status = Int(route) ?? 200
        var fields = status == 429 ? ["Retry-After": "60"] : ["X-Page": "2"]
        fields["X-Attempt"] = request.value(forHTTPHeaderField: "X-Attempt")
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: fields
        )!
        let name = request.value(forHTTPHeaderField: "X-Name") ?? request.httpMethod ?? "GET"
        let item = Item(id: Int(url.deletingLastPathComponent().lastPathComponent) ?? 1, name: name)
        do {
            let body: Data
            switch route {
            case "204", "205": body = Data()
            case "bytes": body = Data([0, 255, 42])
            case "snake": body = Data(#"{"item_count":7}"#.utf8)
            case "invalid": body = Data(route.utf8)
            default: body = try JSONEncoder().encode(item)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {
        if let url = request.url, url.lastPathComponent == "wait" {
            NotificationCenter.default.post(name: .init(url.absoluteString), object: "stopped")
        }
    }
}
