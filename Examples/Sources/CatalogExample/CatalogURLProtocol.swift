import Foundation

// Intercept every request so an unexpected route fails locally.
nonisolated final class CatalogURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, url.host == "catalog.example.com",
                request.value(forHTTPHeaderField: "X-Client") == "Catalog"
            else {
                throw URLError(.badURL)
            }
            let (status, body) = try route(url)
            var fields: [String: String] = [:]
            if status == 429 { fields["Retry-After"] = "60" }
            if url.path == "/v1/products", status == 200 { fields["X-Page"] = "1" }
            if !body.isEmpty {
                fields["Content-Type"] = url.path == "/v1/labels/42" ? "text/plain" : "application/json"
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: fields
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !body.isEmpty {
                client?.urlProtocol(self, didLoad: Data(body.utf8))
            }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private func route(_ url: URL) throws -> (Int, String) {
        switch (request.httpMethod, url.path) {
        case ("GET", "/v1/products"):
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            if items == [URLQueryItem(name: "page", value: "1")] {
                return (200, #"[{"id":42,"title":"Tea tin"},{"id":73,"title":"Water bottle"}]"#)
            }
            if items == [URLQueryItem(name: "page", value: "2")] {
                return (429, #"{"error":"rate_limited"}"#)
            }
            guard items == [URLQueryItem(name: "q", value: "Tea & coffee")] else {
                return (400, "{}")
            }
            return (200, #"[{"id":42,"title":"Tea tin"}]"#)
        case ("PUT", "/v1/products/42"):
            guard request.value(forHTTPHeaderField: "Content-Type") == "application/json",
                try JSONDecoder().decode(Product.self, from: requestBody())
                    == Product(id: 42, title: "Tea set")
            else { return (400, "{}") }
            return (200, #"{"id":42,"title":"Tea set"}"#)
        case ("PATCH", "/v1/products/42"):
            guard request.value(forHTTPHeaderField: "Content-Type") == "application/merge-patch+json",
                try JSONDecoder().decode([String: String].self, from: requestBody()) == [
                    "title": "Travel tea set"
                ]
            else { return (400, "{}") }
            return (200, #"{"id":42,"title":"Travel tea set"}"#)
        case ("GET", "/v1/labels/42"):
            return (200, "Tea tin")
        case ("POST", "/v1/labels"):
            let form = String(decoding: try requestBody(), as: UTF8.self)
            let type = request.value(forHTTPHeaderField: "Content-Type") ?? ""
            let prefix = "multipart/form-data; boundary="
            guard type.hasPrefix(prefix), form.hasSuffix("--\(type.dropFirst(prefix.count))--\r\n"),
                form.contains("name=\"productID\"\r\n\r\n42\r\n"),
                form.contains("name=\"label\"; filename=\"label.txt\""),
                form.contains("Content-Type: text/plain\r\n\r\nTea tin\r\n")
            else { return (400, "{}") }
            return (204, "")
        case ("POST", "/v1/favorites"):
            guard request.value(forHTTPHeaderField: "Content-Type") == "application/json",
                try JSONDecoder().decode([String: Int].self, from: requestBody()) == ["productID": 42]
            else { return (400, "{}") }
            return (201, #"{"id":17,"productID":42}"#)
        case ("DELETE", "/v1/favorites/17"):
            return (204, "")
        case ("DELETE", "/v1/favorites/999"):
            return (404, #"{"error":"missing_favorite"}"#)
        default:
            throw URLError(.unsupportedURL)
        }
    }

    // URLSession can present even a small body as a stream to a URL protocol.
    private func requestBody() throws -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { throw URLError(.badURL) }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 256)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { throw stream.streamError ?? URLError(.cannotDecodeRawData) }
            if count == 0 { return body }
            body.append(contentsOf: buffer.prefix(count))
        }
    }
}
