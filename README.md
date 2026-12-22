# RequestableNetworker

Networker is a small async HTTPS client for iOS and macOS. Describe the request and expected response
in one call. Reuse a client for authentication, JSON decoding and redirect rules across a service.
The package uses Foundation and has no third-party dependencies.

[Quick start](#quick-start) · [Runnable example](Examples/README.md) ·
[Request guide](Sources/Networker/Documentation.docc/MakingRequests.md) ·
[Responses and mocks](Sources/Networker/Documentation.docc/HandlingResponses.md) ·
[Migration from 1.1.0](#migration-from-110) · [Release notes](CHANGELOG.md)

## Quick start

This guide covers **Networker 2.0**. Run the [offline catalog](Examples/README.md) from the checkout
on macOS. All ten checks use a local fixture. No API key or remote service is required.

```sh
xcrun swift run --package-path Examples CatalogExample
```

For your service, create the client once with an HTTPS base URL, including any version prefix.
The example below reads products, creates a favorite and removes it using the ID returned by the server.

```swift
import Foundation
import Networker

nonisolated struct Product: Decodable, Sendable {
    let id: Int
    let title: String
}

nonisolated struct Favorite: Decodable, Sendable {
    let id: Int
}

nonisolated func tryFavorite(using client: Networker) async throws {
    let products = try await client.send(.get("products", as: [Product].self))
    guard let product = products.first else { return }

    let favorite = try await client.send(
        .post("favorites", body: ["productID": product.id], as: Favorite.self)
    )
    try await client.send(.delete("favorites/\(favorite.id)"))
}

let client = Networker(baseURL: URL(string: "https://catalog.example.com/v1")!)
```

In a function returning `[Product]`, Swift can infer the model from `try await client.send(.get("products"))`.
See [Catalog.swift](Examples/Sources/CatalogExample/Catalog.swift) for query parameters, JSON, multipart
and access to response headers. In Xcode, choose **Product → Build Documentation** for the DocC guides.

## Installation

Use Swift tools 6.2 or later. The package builds in Swift 6 language mode and targets iOS 15 and macOS 13.
Before the 2.0.0 tag is available, use a local checkout as shown in
[Examples/Package.swift](Examples/Package.swift). For sibling directories, add the following dependency.

```swift
.package(path: "../RequestableNetworker")
```

Once the 2.0.0 tag is available, use the repository URL with SwiftPM or Xcode.

```swift
.package(url: "https://github.com/AndreKuts/RequestableNetworker.git", from: "2.0.0")
```

In both cases, add the **Networker** product to your target.

```swift
.product(name: "Networker", package: "RequestableNetworker")
```

The published [1.1.0](https://github.com/AndreKuts/RequestableNetworker/tree/1.1.0) API supports iOS 13
and macOS 10.15 with Swift tools 5.10. Consumers on that version can migrate independently.

## Choose a result

| Call                                         | Result                                                     |
| -------------------------------------------- | ---------------------------------------------------------- |
| `client.send(.get("items", as: [Int].self))` | Decoded JSON after a successful HTTP status.               |
| `client.response(for: request)`              | Value, `statusCode`, `http` and `[header: "X-Page"]`.      |
| `client.send(.delete("items/42"))`           | Completion after a successful zero-byte response.          |
| `client.data(for: url)`                      | Original bytes, including an empty body.                   |

Use `try await` for each call. JSON models conform to `Decodable` and `Sendable`. Supply a configured
`JSONDecoder` when creating the client and leave its configuration unchanged during use.
For other body formats, pass `Data` and headers to `HTTPRequest` directly. A plain path is relative
to the base URL. A Foundation URL created with `URL(string:relativeTo:)` uses its own base before the
client checks the origin. Pass ordered `URLQueryItem` values separately, including any repeated keys.
Use query items for GET parameters. A body or stream throws `NetworkerError.getRequestWithBody`.

For JSON writes use `.post`, `.put` for a full replacement or `.patch` for a partial update.
All three support custom headers and a `JSONEncoder`. Set the patch media type required by your service.
The [request guide](Sources/Networker/Documentation.docc/MakingRequests.md) shows both update methods.

The client validates 200 through 299 before decoding. Select `EmptyResponse.self` for a zero-byte POST
or PATCH result. Whitespace, `null` and `{}` count as data. Status 204 or 205 with a body fails validation.

## Sessions and security

- Reuse a `Networker` across tasks. Each instance owns a foreground session. Its configuration, optional
  delegate and serial delegate queue are supplied at initialization. Background sessions are unsupported.
- Only HTTPS URLs without embedded credentials are accepted. A base URL restricts initial and modified
  requests to its host and effective port. Use a separate uncredentialed client for arbitrary image URLs.
- Same-origin HTTPS redirects are followed by default. Another host or port requires an explicit decision
  from the supplied `URLSessionTaskDelegate`. Inspect the new URL and strip sensitive fields and bodies
  before approving it. Rewritten destinations still require HTTPS. A declined redirect surfaces as 3xx.
- `Networker(isCertificateValid:)` requires a positive `@Sendable` callback and system trust.
  Treat `SecTrust` as read-only. A custom authentication delegate is responsible for its own trust handling.
- Use the [async request modifier](Sources/Networker/Documentation.docc/MakingRequests.md) for rotating
  credentials. It receives a fresh copy of the original request before each attempt. Avoid strong reference
  cycles between the client, its modifier and its delegate.

## Failures, cancellation and retries

Catch `NetworkerError.statusCodeError(let code, let body, let headers)` for an unsuccessful HTTP status.
Choose `includeErrorBody: false` to drop the body. The final response headers remain available.
Use `error[header: "Retry-After"]` for case-insensitive lookup on a `NetworkerError`.
See [handling HTTP 429](Sources/Networker/Documentation.docc/HandlingResponses.md).

`NetworkerError` conforms to `LocalizedError`. Its descriptions omit URLs, header fields and payloads.
Inspect the error case for program logic. The body and headers can contain sensitive data, including
cookies. Keep them out of logs. Transport, modifier and decoding errors propagate separately.

Cancel the calling task to stop a transfer or retry delay. Handle both `CancellationError` and
`URLError.cancelled`. Check cancellation before updating UI state on the main actor. The asynchronous
`cancelAllRequests()` cancels a snapshot of active session tasks. It leaves the client usable. For sign-out,
also cancel the tasks that may be fetching credentials or waiting to retry.

Networker adds no retries by default. Set `retryPolicy: RetryPolicy(maxAttempts: 3)` for up to three
GET attempts including the initial one. Delays start at 0.5 seconds and double up to 30 seconds.
Eligible failures are timeouts, lost connections, inability to connect to the host and statuses 408, 429,
500, 502, 503 and 504. `Retry-After` in seconds or IMF-fixdate sets a lower bound. An invalid value or
a delay above the configured maximum stops retries.

A retry requires GET throughout the previous attempt. If a redirect handler turns the first GET into
a POST, the client follows that decision once. A later redirect back to GET cannot restore retries.
During a retry, changing the method in the modifier throws `NetworkerError.invalidRetryMethod`.
On a retry, redirects must also remain GET. A GET with a body is rejected on every redirect.
Declined redirects surface as the original 3xx status.
See [HTTP retry semantics](https://www.rfc-editor.org/rfc/rfc9110.html#section-9.2.2).

## Limits and performance

Requests default to `reloadIgnoringLocalAndRemoteCacheData`. The library adds no separate cache. The
entire response and any [multipart form](https://www.rfc-editor.org/rfc/rfc7578.html) must fit in memory.
Use URLSession directly for streams, large files, background transfers or a single simple request.
The [Release benchmark](Benchmarks/Benchmark.swift) measures assembly and decoding without a network.
See [measurement instructions](CONTRIBUTING.md#performance-checks).

## Migration from 1.1.0

This is a source-breaking major version. Update deployment targets and build tooling first.
Replace each request wrapper with a typed operation. For example, the following 1.1.0 function
requires a separate request type and a session owned by the caller.

```swift
import Foundation
import Networker

struct IDs: Requestable {
    let endpoint: Endpoint
}

func loadIDs(session: URLSession, url: URL) async throws -> [Int] {
    let client = Networker(session: session)
    return try await client.getAsync(type: [Int].self, requestable: IDs(endpoint: .root(url: url)))
}
```

In 2.0 inject a reusable client. For an absolute URL use `HTTPRequest` directly.

```swift
import Foundation
import Networker

nonisolated func loadIDs(client: any NetworkerProtocol, url: URL) async throws -> [Int] {
    try await client.send(HTTPRequest(url))
}
```

| Previous API                                 | Migration                                                   |
| -------------------------------------------- | ----------------------------------------------------------- |
| `getPublisher`, Combine subscriptions        | Use `try await send` and cancel the owning task.            |
| `getAsync`, `Requestable`                    | Use `send` with a typed `HTTPRequest`.                      |
| `HostProvider`, `Endpoint`                   | Use `baseURL` and a relative path.                          |
| `ParametersEncoder`, `Parameters`, `Headers` | Use `Encodable`, `Data` and `[String: String]`.             |
| `NetworkerDependency` and its default type   | Inject a decoder or process raw bytes in the service.       |
| `HTTPResponseType` and `.unowned`            | Check `statusCode` or match `statusCodeError`.              |
| `SSLPiningDelegate`                          | Use `SSLDelegate` with a sendable certificate check.        |
| `NetworkerProtocol` mocks                    | Implement `response(for:)` and adopt `Sendable`.            |

Replace `Networker(session: session)` with `Networker(configuration: session.configuration,
delegate: session.delegate, delegateQueue: session.delegateQueue)` where appropriate. Prefer a fresh
configuration if your delegate assumes the identity of the old session. Tasks and connection pools
are separate. Configuration objects such as cookie storage may still be shared. The client is now a
final class. Review any exhaustive error switches for the new validation cases.

Update `catch` and `switch` patterns from `.statusCodeError(let code, let body)` to
`.statusCodeError(let code, let body, _)` or bind the third value to inspect headers.
Existing fixtures can still construct `.statusCodeError(404, nil)` with empty headers.

Change certificate callbacks from `@escaping (SecTrust) -> Bool` to `@escaping @Sendable (SecTrust) -> Bool`.
Capture immutable state. A callback can reject a certificate but cannot override system rejection.
Move HTTP URLs to HTTPS and check redirect destinations, including any CDN ports.

For image downloads, replace custom data wrappers with `try await images.data(for: url)` on a separate
client without authorization headers. For a test double, see the
[fixture example](Sources/Networker/Documentation.docc/HandlingResponses.md).

## Contributing and license

Read [CONTRIBUTING.md](CONTRIBUTING.md) for checks and conventions. The repository uses
[The Unlicense](LICENSE).
