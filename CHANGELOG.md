# Networker release notes

## 2.0.0

Networker 2.0 uses async/await throughout. It requires Swift tools 6.2 or later, builds in Swift 6
language mode and supports iOS 15 and macOS 13 or later. The library has no third-party dependencies.
See the [migration guide](README.md#migration-from-110) before upgrading from 1.1.0.

### Breaking changes

- Replace Combine publishers and `getAsync` with `send`, `response(for:)` or `data(for:)`.
  The request declares its response type. JSON models must conform to `Decodable` and `Sendable`.
- Replace `Requestable`, `HostProvider`, `Endpoint` and custom parameter encoders with `HTTPRequest`,
  a base URL, query items and typed bodies. Use a configured `JSONDecoder` or decode raw data in the app.
- `Networker` is a final class that owns a foreground session. Pass a configuration, delegate and queue
  in place of an existing session. Test doubles implement the single `NetworkerProtocol` requirement.
- HTTP failures now carry the status, optional body and final headers. Update two-value patterns to
  `.statusCodeError(let code, let body, _)`. Handle new validation cases in exhaustive switches.
- Only HTTPS destinations without embedded credentials are accepted. A base URL restricts initial
  and modified requests to one origin. Redirects to another host or port require delegate approval.
  Certificate callbacks must be `@Sendable` and a positive result still requires system trust.
- Use `EmptyResponse` for a zero-byte success. Responses with status 204 or 205 must have no body.

### Requests and responses

- Use `.get`, `.post`, `.put`, `.patch` and `.delete` for common operations. JSON requests support
  custom encoders and content types. `MultipartForm` builds small uploads in memory.
- Inspect status and headers with `HTTPResponse`. On failure, read a field such as `Retry-After`
  with `error[header: "Retry-After"]`, even with `includeErrorBody: false`.
- `NetworkerError` provides descriptions through `LocalizedError`. Descriptions and standard Swift
  reflection omit URLs, header values and payloads. Treat the underlying fields as sensitive.
- Use `modifyRequest` to refresh credentials before each attempt. Optional GET retries use bounded
  exponential backoff and respect `Retry-After`. An approved write during a redirect prevents a retry.
- Cancel the calling task to stop a transfer or retry delay. `cancelAllRequests()` cancels a snapshot
  of the client's active URLSession tasks.

Try the [offline catalog](Examples/README.md) to exercise ten scenarios without a server.
