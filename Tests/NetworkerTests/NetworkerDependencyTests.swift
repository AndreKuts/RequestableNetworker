//
//  NetworkerDependencyTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("NetworkerDependency")
struct NetworkerDependencyTests {

    let dependency = DefaultNetworkerDependency()
    let base = URL(string: "https://api.example.com")!

    private func httpResponse(status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: base, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    @Test func successResponseDecodes() throws {
        let item = Item(id: 1, name: "Alice")
        let decoded: Item = try dependency.validateAndDecode(
            response: httpResponse(status: 200),
            withData: JSONEncoder().encode(item)
        )
        #expect(decoded == item)
    }

    @Test(arguments: [200, 201, 204, 299])
    func all2xxCodesSucceed(code: Int) throws {
        let item = Item(id: 1, name: "Alice")
        let decoded: Item = try dependency.validateAndDecode(
            response: httpResponse(status: code),
            withData: JSONEncoder().encode(item)
        )
        #expect(decoded.id == item.id)
    }

    @Test func clientErrorThrowsStatusCodeError() throws {
        let body = Data("{\"error\":\"not found\"}".utf8)
        #expect {
            try dependency.validateAndDecode(
                response: httpResponse(status: 404), withData: body
            ) as Item
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, let data) = error else { return false }
            return code == 404 && data == body
        }
    }

    @Test func serverErrorThrowsStatusCodeError() throws {
        #expect {
            try dependency.validateAndDecode(
                response: httpResponse(status: 500), withData: Data()
            ) as Item
        } throws: { error in
            guard case NetworkerError.statusCodeError(let code, _) = error else { return false }
            return code == 500
        }
    }

    @Test func nonHTTPResponseThrowsNoResponse() {
        let response = URLResponse(url: base, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
        #expect {
            try dependency.validateAndDecode(response: response, withData: Data()) as Item
        } throws: { error in
            if case NetworkerError.noResponse = error { return true }
            return false
        }
    }
}
