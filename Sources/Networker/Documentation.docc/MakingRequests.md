# Making requests

Keep authentication and session configuration in one client per HTTPS origin.

## Configure a client

Supply a base URL to restrict the host and effective port of initial and modified requests.
The asynchronous modifier receives the original request for each attempt, so it can fetch current
credentials from an actor. Keep any state captured by the closure safe for concurrent use.

```swift
import Foundation
import Networker

nonisolated func makeClient(
    baseURL: URL, token: @escaping @Sendable () async throws -> String
) -> Networker {
    Networker(baseURL: baseURL, configuration: .ephemeral, includeErrorBody: false) { request in
        var modified = request
        let current = try await token()
        modified.setValue("Bearer \(current)", forHTTPHeaderField: "Authorization")
        return modified
    }
}
```

A client owns its foreground session and retains the session delegate. Avoid capturing the client
strongly in the modifier or delegate. Background configurations fail with `URLError.unsupportedURL`.

The task delegate blocks HTTP redirects and URLs with embedded credentials. It follows same-origin
HTTPS redirects by default. If you supply a redirect handler, inspect the destination, headers, method
and body before granting approval. An accepted request still has to pass the HTTPS checks.
An approved write during the first attempt prevents automatic retries for that entire operation.
During retries, a redirect that changes the method is declined. A modifier that changes the method
throws ``NetworkerError/invalidRetryMethod`` before the client sends the retry.

## Build a request

Use a plain relative path and separate query items. A path of `products` on a base ending in `/v1`
resolves to `/v1/products`. A URL created relative to another URL is resolved against its own base
before appending query items. The client still checks its origin. Supply individual header names once,
regardless of case. GET requests with a body or stream fail with ``NetworkerError/getRequestWithBody``.
A redirect proposing a GET with a body is declined.

```swift
import Foundation
import Networker

nonisolated func search(_ text: String, using client: any NetworkerProtocol) async throws -> [Int] {
    let query = [URLQueryItem(name: "q", value: text)]
    return try await client.send(.get("product-ids", query: query))
}
```

## Update a resource

Use `.put` to replace a representation and `.patch` to send changes. The server defines the patch
format. Both methods encode JSON immediately, default to `application/json` and preserve an explicit
content type. Supply a custom `JSONEncoder` with `encoder:` if needed.

```swift
import Foundation
import Networker

nonisolated struct Product: Codable, Sendable {
    let id: Int
    let title: String
}

nonisolated func replace(_ product: Product, using client: any NetworkerProtocol) async throws -> Product {
    try await client.send(.put("products/\(product.id)", body: product))
}

nonisolated func rename(
    id: Int, to title: String, using client: any NetworkerProtocol
) async throws -> Product {
    try await client.send(
        .patch(
            "products/\(id)", body: ["title": title],
            headers: ["Content-Type": "application/merge-patch+json"]
        )
    )
}
```

Use `.post` for JSON or multipart and `.json` for a method selected at runtime. Use ``HTTPRequest``
with an explicit `Data` body for other formats. See <doc:HandlingResponses> for decoding and cancellation.
