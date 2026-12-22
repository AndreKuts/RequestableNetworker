# Catalog example

Run a shopping flow against an in-memory service. This separate executable depends on your local checkout.
Use macOS 13 or later and Xcode with Swift 6.2 or later.

From the repository root, run the example without credentials or a server.

```sh
xcrun swift run --package-path Examples CatalogExample
```

A successful run prints ten checks and exits with status zero.

```text
GET     Search preserved the ampersand and returned one match.
GET     Read two products and the page number from the response.
429     Read Retry-After with error bodies disabled.
POST    Created a favorite from a JSON request.
DELETE  Accepted an empty 204 response.
GET     Downloaded a label as raw bytes.
POST    Uploaded a label and product ID as multipart form data.
PUT     Replaced a product with its complete JSON representation.
PATCH   Changed only the title with JSON Merge Patch.
404     Handled a missing favorite without logging the response body.
```

## Follow a request

1. Open [Catalog.swift](Sources/CatalogExample/Catalog.swift). The service accepts any `NetworkerProtocol`.
   Search uses a query item to keep `Tea & coffee` together. The product list returns response metadata
   so the caller can read a page number. The second page returns HTTP 429 with a 60-second retry delay.
   The client reads the header without waiting or retaining the error body.
2. Follow [CatalogExample.swift](Sources/CatalogExample/CatalogExample.swift). The client adds a shared
   header. The service creates a favorite for the first match and deletes it using the returned favorite
   ID. It downloads and uploads a label, replaces the product with PUT, changes its title with PATCH
   and handles a missing favorite.
3. Inspect [CatalogURLProtocol.swift](Sources/CatalogExample/CatalogURLProtocol.swift). The fixture checks
   the method, path, query, shared header, content type and payload. It rejects unknown routes locally
   and stores no state between calls.

Try changing the query name from `q` to `query` in the service. The fixture returns 400 and the program
exits with a failure. Restore the original name to pass the check.

## Use the service in an app

Copy the models and service from `Catalog.swift`. Adapt the paths and fields to your API. Supply an HTTPS
base URL and reuse the resulting service. Keep the fixture and command-line entry point in the example.

```swift
import Foundation
import Networker

nonisolated func makeCatalog(baseURL: URL) -> Catalog {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 15
    return Catalog(client: Networker(baseURL: baseURL, configuration: configuration))
}
```

See [request configuration](../Sources/Networker/Documentation.docc/MakingRequests.md) for authentication
and [response handling](../Sources/Networker/Documentation.docc/HandlingResponses.md) for a test double.
