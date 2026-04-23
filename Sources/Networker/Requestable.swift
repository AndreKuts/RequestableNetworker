//
//  Created by Andrew Kuts on 2022-12-02.
//

import Foundation

public typealias Headers = [String : String]
public typealias Parameters = [String : Any]

public protocol Requestable {

	var method: HTTPMethod { get }
	var headers: Headers? { get }
	var body: Data? { get }
	var endpoint: Endpoint { get }
	var encoder: ParametersEncoder { get }
	func makeURLRequest() -> URLRequest

}

public extension Requestable {

	var method: HTTPMethod { .get }

	var headers: Headers? { nil }

	var body: Data? { nil }

	var encoder: ParametersEncoder {
		DefaultParametersEncoder.shared
	}

	func makeURLRequest() -> URLRequest {
		var request = encoder.encode(self)
		request.httpMethod = method.rawValue
		request.allHTTPHeaderFields = makeHeaders()
		return request
	}

	private func makeHeaders() -> [String: String] {
		var result = encoder.headers ?? [:]

		for header in self.headers ?? [:] {
			result[header.key] = header.value
		}

		return result
	}

}
