# Handling responses

Read metadata, decode the body and distinguish HTTP failures from transport errors.

## Inspect a page

The final HTTP response is available through ``HTTPResponse/http``. Header lookup ignores case.
The client requires a status from 200 through 299 before decoding.

```swift
import Foundation
import Networker

nonisolated func nextPage(using client: any NetworkerProtocol) async throws -> String? {
    let page = try await client.response(for: .get("product-ids", as: [Int].self))
    return page[header: "X-Next-Page"]
}
```

## Choose a body type

- A JSON model must conform to `Decodable` and `Sendable`. Configure the decoder before sharing the client.
- `Data` returns the original bytes, including a zero-length body.
- ``EmptyResponse`` accepts exactly zero bytes. A JSON object, whitespace and `null` all count as data.
- A body on status 204 or 205 fails validation even when the requested type is `Data`.

## Handle failures

An unsuccessful HTTP status throws ``NetworkerError/statusCodeError(_:_:headers:)`` with the status,
optional body and headers from the final response. Set `includeErrorBody` to `false` to drop the body.
Look up individual headers without regard to case, even when the body is absent.

```swift
import Foundation
import Networker

nonisolated func retryAfter(_ error: Error) -> String? {
    guard let failure = error as? NetworkerError,
        case .statusCodeError(429, _, _) = failure else { return nil }
    return failure[header: "Retry-After"]
}
```

The field can contain seconds or an HTTP date. Match the status code for program logic.
Use `localizedDescription` for a short diagnostic. Descriptions of ``NetworkerError`` omit the URL,
body and header fields. The associated values can contain sensitive information. Transport, modifier
and decoding errors propagate separately. Avoid logging arbitrary errors.

## Cancel a request

Retries are disabled by default. ``RetryPolicy`` only retries eligible GET requests. Cancel the calling
task to stop a transfer or an outstanding retry delay. A request modifier that suspends should cooperate
with cancellation. A transfer can throw `URLError.cancelled` and Swift cancellation checks can throw
`CancellationError`. Check cancellation before publishing results to the UI on the main actor.

## Test a service

Implement ``NetworkerProtocol`` and construct a response using the same decoder as your service.

```swift
import Foundation
import Networker

nonisolated struct Fixture: NetworkerProtocol {
    let http: HTTPURLResponse
    let body: Data

    func response<Value>(for request: HTTPRequest<Value>) async throws -> HTTPResponse<Value> {
        try HTTPResponse(data: body, http: http)
    }
}
```
