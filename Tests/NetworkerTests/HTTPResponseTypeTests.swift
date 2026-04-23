//
//  HTTPResponseTypeTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("HTTPResponseType")
struct HTTPResponseTypeTests {

    @Test(arguments: [100, 150, 199])
    func infoRange(code: Int) {
        guard case .info(let c) = HTTPResponseType(rawValue: code) else {
            Issue.record("Expected .info for \(code)"); return
        }
        #expect(c == code)
    }

    @Test(arguments: [200, 201, 204, 299])
    func successRange(code: Int) {
        guard case .success(let c) = HTTPResponseType(rawValue: code) else {
            Issue.record("Expected .success for \(code)"); return
        }
        #expect(c == code)
    }

    @Test(arguments: [300, 301, 302, 399])
    func redirectRange(code: Int) {
        guard case .redirect(let c) = HTTPResponseType(rawValue: code) else {
            Issue.record("Expected .redirect for \(code)"); return
        }
        #expect(c == code)
    }

    @Test(arguments: [400, 401, 403, 404, 422, 499])
    func clientErrorRange(code: Int) {
        guard case .clientError(let c) = HTTPResponseType(rawValue: code) else {
            Issue.record("Expected .clientError for \(code)"); return
        }
        #expect(c == code)
    }

    @Test(arguments: [500, 502, 503, 599])
    func serverErrorRange(code: Int) {
        guard case .serverError(let c) = HTTPResponseType(rawValue: code) else {
            Issue.record("Expected .serverError for \(code)"); return
        }
        #expect(c == code)
    }

    @Test func unownedForOutOfRangeCode() {
        guard case .unowned(let c) = HTTPResponseType(rawValue: 0) else {
            Issue.record("Expected .unowned for 0"); return
        }
        #expect(c == 0)
    }
}
