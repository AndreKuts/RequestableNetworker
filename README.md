# RequestableNetworker

A lightweight, protocol-oriented networking library for Swift. Wraps `URLSession` with a clean `Requestable` contract and provides both `async/await` and Combine entry points, optional SSL pinning, and a pluggable response validator/decoder — all with zero third-party dependencies.

## Requirements

- iOS 13+ / macOS 10.15+
- Swift 5.7+

## Installation

### Swift Package Manager

Add the dependency in `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/your-org/RequestableNetworker", from: "1.1.0")
]
```

Or add it via **Xcode → File → Add Package Dependencies**.

---

## Quick start

### 1. Define a host

Conform your base-URL type to `HostProvider`:

```swift
import Networker

struct API: HostProvider {
    var url: URL { URL(string: "https://api.example.com")! }
}
```

### 2. Model a request

Adopt `Requestable` for each endpoint. Every property has a default, so you only override what you need:

```swift
struct GetUserRequest: Requestable {
    let userID: Int
    var endpoint: Endpoint { API().endpoint(append: "users/\(userID)") }
}

struct CreateUserRequest: Requestable {
    var method: HTTPMethod { .post }
    var endpoint: Endpoint { API().endpoint(append: "users") }
    var headers: Headers? { ["Content-Type": "application/json"] }
    var body: Data? { try? JSONEncoder().encode(payload) }

    let payload: UserPayload
}

struct UserPayload: Encodable {
    let name: String
    let email: String
}
```

### 3. Define a response model

```swift
struct User: Decodable {
    let id: Int
    let name: String
    let email: String
}
```

### 4. Make requests

**async/await**

```swift
let networker = Networker()

// GET
let user: User = try await networker.getAsync(type: User.self, requestable: GetUserRequest(userID: 42))

// POST
let created: User = try await networker.getAsync(
    type: User.self,
    requestable: CreateUserRequest(payload: UserPayload(name: "Alice", email: "alice@example.com"))
)
```

**Combine**

```swift
import Combine

var cancellables = Set<AnyCancellable>()

networker
    .getPublisher(type: User.self, requestable: GetUserRequest(userID: 42))
    .receive(on: DispatchQueue.main)
    .sink(
        receiveCompletion: { print($0) },
        receiveValue: { user in print(user.name) }
    )
    .store(in: &cancellables)
```

---

## SSL Pinning

Pass a validation closure to the pinning initializer. Return `true` to accept the certificate, `false` to reject it:

```swift
let networker = Networker(isCertificateValid: { serverTrust in
    // Compare serverTrust against your bundled certificate
    return myPinningCheck(serverTrust)
})
```

`SSLDelegate` handles only `NSURLAuthenticationMethodServerTrust` challenges. All other challenge types (basic auth, client certs, etc.) fall through to `URLSession`'s default handling.

---

## Custom decoder

Inject a pre-configured `JSONDecoder` — useful for snake_case APIs or custom date strategies:

```swift
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase
decoder.dateDecodingStrategy = .iso8601

let networker = Networker(dependency: DefaultNetworkerDependency(decoder: decoder))
```

---

## Custom request encoder

Implement `ParametersEncoder` to take full control of how a `Requestable` is turned into a `URLRequest` — for example to add query parameters or a multipart body:

```swift
struct QueryEncoder: ParametersEncoder {
    let headers: Headers? = nil

    func encode<T: Requestable>(_ requestable: T) -> URLRequest {
        var components = URLComponents(url: requestable.endpoint.url, resolvingAgainstBaseURL: false)!
        // append query items here
        var request = URLRequest(url: components.url!)
        request.httpBody = requestable.body
        return request
    }
}
```

Then opt in per request:

```swift
struct SearchRequest: Requestable {
    var endpoint: Endpoint { API().endpoint(append: "search") }
    var encoder: ParametersEncoder { QueryEncoder() }
}
```

---

## Error handling

`NetworkerError` covers the two failure modes thrown by the library:

| Case | When thrown |
|------|-------------|
| `noResponse` | The `URLResponse` could not be cast to `HTTPURLResponse` |
| `statusCodeError(Int, Data?)` | The HTTP status code is outside the 2xx range; the raw response body is included for debugging |

```swift
do {
    let user: User = try await networker.getAsync(type: User.self, requestable: GetUserRequest(userID: 99))
} catch NetworkerError.statusCodeError(let code, let data) {
    print("Server returned \(code)")
} catch NetworkerError.noResponse {
    print("No HTTP response received")
} catch {
    print("Decoding or transport error:", error)
}
```

---

## Architecture overview

| Type | Role |
|------|------|
| `Requestable` | Protocol that describes a single API call (method, endpoint, headers, body) |
| `HostProvider` | Protocol that provides a base `URL` and builds `Endpoint` values |
| `Endpoint` | Structured type that assembles a final `URL` from a root plus path components |
| `Networker` | Executes requests via `URLSession`; returns `async` values or Combine publishers |
| `NetworkerProtocol` | Abstraction over `Networker` for dependency injection and testing |
| `NetworkerDependency` | Validates the HTTP status code and decodes the response body |
| `ParametersEncoder` | Builds a `URLRequest` from a `Requestable`; swap to customise encoding |
| `SSLDelegate` | `URLSessionDelegate` that enforces certificate pinning |

---

## License

MIT
