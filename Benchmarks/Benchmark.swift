import Foundation
import Networker

private struct Record: Decodable {
    let id: Int
}

private func measure(_ label: String, operation: () throws -> Int) rethrows {
    let batch = 500
    var samples = [UInt64]()
    for index in -10..<101 {
        let start = DispatchTime.now().uptimeNanoseconds
        let checksum = try autoreleasepool {
            var total = 0
            for _ in 0..<batch {
                total += try operation()
            }
            return total
        }
        let duration = DispatchTime.now().uptimeNanoseconds - start
        precondition(checksum == batch * 42)
        if index >= 0 {
            samples.append(duration / UInt64(batch))
        }
    }
    samples.sort()
    print(label, "ns/op min, median, p95, max", samples[0], samples[50], samples[95], samples[100])
}

let base = URL(string: "https://api.example.com")!
private let lookup = HTTPRequest<Record>("items/42", headers: ["Accept": "application/json"])
let response: URLResponse = HTTPURLResponse(url: base, statusCode: 200, httpVersion: nil, headerFields: nil)!
let data = Data(#"{"id":42}"#.utf8)
let decoder = JSONDecoder()

private func check(_ request: URLRequest) -> Int {
    precondition(request.httpMethod == "GET")
    precondition(request.value(forHTTPHeaderField: "Accept") == "application/json")
    return Int(request.url!.lastPathComponent)!
}

try measure("request") {
    check(try lookup.urlRequest(relativeTo: base))
}
measure("native-request") {
    var request = URLRequest(
        url: base.appendingPathComponent("items/42"),
        cachePolicy: .reloadIgnoringLocalAndRemoteCacheData
    )
    request.httpMethod = "GET"
    request.allHTTPHeaderFields = lookup.headers
    return check(request)
}
try measure("decode") {
    guard let http = response as? HTTPURLResponse else { throw NetworkerError.noResponse }
    return try HTTPResponse<Record>(data: data, http: http, decoder: decoder).value.id
}
try measure("native-decode") {
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
        throw URLError(.badServerResponse)
    }
    return try decoder.decode(Record.self, from: data).id
}
