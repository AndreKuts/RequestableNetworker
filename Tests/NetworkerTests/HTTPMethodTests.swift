//
//  HTTPMethodTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("HTTPMethod")
struct HTTPMethodTests {

    @Test func rawValuesAreUppercase() {
        #expect(HTTPMethod.get.rawValue    == "GET")
        #expect(HTTPMethod.post.rawValue   == "POST")
        #expect(HTTPMethod.put.rawValue    == "PUT")
        #expect(HTTPMethod.patch.rawValue  == "PATCH")
        #expect(HTTPMethod.delete.rawValue == "DELETE")
    }
}
