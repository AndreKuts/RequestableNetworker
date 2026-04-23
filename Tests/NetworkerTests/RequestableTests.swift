//
//  RequestableTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("Requestable")
struct RequestableTests {

    let base = URL(string: "https://api.example.com")!

    @Test func defaultHTTPMethodIsGET() {
        #expect(MockRequest(endpoint: .root(url: base)).makeURLRequest().httpMethod == "GET")
    }

    @Test(arguments: [HTTPMethod.get, .post, .put, .patch, .delete])
    func allMethodsAreUppercase(method: HTTPMethod) {
        let req = MockRequest(endpoint: .root(url: base), method: method).makeURLRequest()
        #expect(req.httpMethod == method.rawValue)
    }

    @Test func endpointURLIsReflectedInRequest() {
        let endpoint = Endpoint.path(endpoint: .root(url: base), path: "users")
        #expect(MockRequest(endpoint: endpoint).makeURLRequest().url?.absoluteString == "https://api.example.com/users")
    }

    @Test func requestHeadersAreIncluded() {
        let req = MockRequest(
            endpoint: .root(url: base),
            headers: ["Authorization": "Bearer token"]
        ).makeURLRequest()
        #expect(req.allHTTPHeaderFields?["Authorization"] == "Bearer token")
    }

    @Test func requestHeadersOverrideEncoderHeaders() {
        struct OverrideRequest: Requestable {
            var endpoint: Endpoint
            var headers: Headers? = ["X-Encoder": "overridden", "X-Request": "yes"]
            var encoder: ParametersEncoder = MockEncoderWithHeaders()
        }
        let req = OverrideRequest(endpoint: .root(url: URL(string: "https://api.example.com")!))
            .makeURLRequest()
        #expect(req.allHTTPHeaderFields?["X-Encoder"] == "overridden")
        #expect(req.allHTTPHeaderFields?["X-Request"] == "yes")
    }

    @Test func encoderHeadersUsedWhenNoRequestHeaders() {
        let req = RequestWithEncoder(endpoint: .root(url: base)).makeURLRequest()
        #expect(req.allHTTPHeaderFields?["X-Encoder"] == "1")
    }

    @Test func bodyIsForwardedToRequest() {
        let body = Data("hello".utf8)
        #expect(MockRequest(endpoint: .root(url: base), body: body).makeURLRequest().httpBody == body)
    }
}
