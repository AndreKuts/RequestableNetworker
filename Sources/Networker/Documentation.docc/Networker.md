# ``Networker``

Send typed HTTPS requests with Swift concurrency.

## Overview

Create a ``Networker/Networker`` for each service and reuse it across tasks. A request pairs the resource
with the expected response type. Use `send(_:)` for a model and `response(for:)` for the final status
and headers. Use `data(for:)` to download a small file.

```swift
import Foundation
import Networker

nonisolated struct Product: Decodable, Sendable {
    let id: Int
    let title: String
}

nonisolated func products(using client: Networker) async throws -> [Product] {
    try await client.send(.get("products"))
}
```

The caller supplies a client configured with an HTTPS base URL. Responses and uploads are buffered in
memory. Use Foundation download or streaming tasks for large transfers.

## Topics

### Getting Started

- <doc:MakingRequests>
- <doc:HandlingResponses>

### Requests and Execution

- ``Networker/Networker``
- ``NetworkerProtocol``
- ``HTTPRequest``
- ``HTTPMethod``
- ``MultipartForm``
- ``RetryPolicy``

### Responses and Errors

- ``HTTPResponse``
- ``EmptyResponse``
- ``NetworkerError``

### Server Trust

- ``SSLDelegate``
