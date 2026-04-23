//
//  HostProviderTests.swift
//  Networker
//
//  Created by Andrew Kuts on 2026-04-23.
//

import Testing
import Foundation
@testable import Networker

@Suite("HostProvider")
struct HostProviderTests {

    private struct TestHost: HostProvider {
        var url: URL { URL(string: "https://api.example.com")! }
    }

    private let host = TestHost()

    @Test func emptyPathReturnsRoot() {
        #expect(host.endpoint(append: "").url == host.url)
    }

    @Test func nonEmptyPathIsAppended() {
        #expect(host.endpoint(append: "users").url.absoluteString == "https://api.example.com/users")
    }
}
