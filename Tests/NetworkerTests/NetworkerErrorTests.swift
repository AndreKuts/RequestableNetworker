import Foundation
import Networker
import Testing

struct NetworkerErrorTests {
    @Test func validationErrorsHaveDistinctDescriptions() {
        let errors: [NetworkerError] = [
            .getRequestWithBody, .invalidRetryMethod, .originMismatch, .invalidHeader,
            .invalidMultipartForm, .noResponse,
        ]
        let descriptions = errors.map { $0.localizedDescription }
        #expect(Set(descriptions).count == errors.count)
        for description in descriptions {
            #expect(!description.isEmpty)
            #expect(!description.contains("NetworkerError"))
        }
    }

    @Test(arguments: [404, 429, 503, 599])
    func localizedStatusIncludesTheNumericCode(code: Int) {
        let error: any Error = NetworkerError.statusCodeError(code, nil)
        #expect(error.localizedDescription.contains("HTTP \(code)"))
    }

    @Test(arguments: [true, false])
    func failedResponsePreservesHeadersIndependentlyOfBody(includeBody: Bool) throws {
        let bytes = Data("rejected".utf8)
        let http = try #require(
            HTTPURLResponse(
                url: base, statusCode: 429, httpVersion: nil,
                headerFields: ["Retry-After": "15", "X-Page": "2"]
            )
        )
        do {
            _ = try HTTPResponse<Data>(data: bytes, http: http, includeErrorBody: includeBody)
            Issue.record("Expected HTTP 429.")
        } catch let error as NetworkerError {
            guard case .statusCodeError(let code, let body, let headers) = error else {
                Issue.record("Expected a status failure.")
                return
            }
            #expect(code == 429)
            #expect(body == (includeBody ? bytes : nil))
            #expect(headers.count == 2)
            #expect(error[header: "retry-after"] == "15")
            #expect(error[header: "X-PAGE"] == "2")
            #expect(error[header: "Missing"] == nil)
        }
    }

    @Test func nonHTTPFailuresHaveNoHeaders() {
        #expect(NetworkerError.noResponse[header: "Retry-After"] == nil)
    }

    @Test func headerValuesAndNamesAreExcludedFromDiagnostics() {
        let marker = UUID().uuidString
        let error = NetworkerError.statusCodeError(
            429, Data(marker.utf8), headers: ["X-\(marker)": marker, "Set-Cookie": marker]
        )
        var details = ""
        dump(error, to: &details)
        let exposed = [
            details, String(describing: error), String(reflecting: error),
            error.localizedDescription, (error as NSError).localizedDescription,
        ].contains { $0.contains(marker) }
        #expect(!exposed)
        #expect(error.localizedDescription.contains("HTTP 429"))
    }
}
