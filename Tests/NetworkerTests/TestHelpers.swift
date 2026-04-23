//
//  TestHelpers.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Foundation
import Combine
@testable import Networker

struct MockRequest: Requestable {
    var endpoint: Endpoint
    var method: HTTPMethod = .get
    var headers: Headers? = nil
    var body: Data? = nil
}

struct MockEncoderWithHeaders: ParametersEncoder {
    let headers: Headers? = ["X-Encoder": "1"]
    func encode<T: Requestable>(_ requestable: T) -> URLRequest {
        URLRequest(url: requestable.endpoint.url)
    }
}

struct RequestWithEncoder: Requestable {
    var endpoint: Endpoint
    var headers: Headers? = nil
    var encoder: ParametersEncoder = MockEncoderWithHeaders()
}

struct Item: Codable, Equatable {
    let id: Int
    let name: String
}

final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.requestHandler else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Combine bridge

// publisher.values requires iOS 15+; this works on iOS 13+.
final class _CancellableBox: @unchecked Sendable {
    var cancellable: AnyCancellable?
}

func awaitFirst<T>(_ publisher: AnyPublisher<T, Error>) async throws -> T {
    let box = _CancellableBox()
    return try await withCheckedThrowingContinuation { continuation in
        box.cancellable = publisher.first().sink(
            receiveCompletion: {
                if case .failure(let error) = $0 { continuation.resume(throwing: error) }
                box.cancellable = nil
            },
            receiveValue: {
                continuation.resume(returning: $0)
                box.cancellable = nil
            }
        )
    }
}
