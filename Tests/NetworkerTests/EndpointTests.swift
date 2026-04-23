//
//  EndpointTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("Endpoint")
struct EndpointTests {

    let base = URL(string: "https://api.example.com")!

    @Test func rootReturnsBaseURL() {
        #expect(Endpoint.root(url: base).url == base)
    }

    @Test func singlePathComponent() {
        let endpoint = Endpoint.path(endpoint: .root(url: base), path: "users")
        #expect(endpoint.url.absoluteString == "https://api.example.com/users")
    }

    @Test func nestedPathComponents() {
        let root  = Endpoint.root(url: base)
        let users = Endpoint.path(endpoint: root,  path: "users")
        let user  = Endpoint.path(endpoint: users, path: "42")
        #expect(user.url.absoluteString == "https://api.example.com/users/42")
    }
}
