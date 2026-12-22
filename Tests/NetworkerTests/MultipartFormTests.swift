import Foundation
import Networker
import Testing

struct MultipartFormTests {
    @Test func multipartPreservesOrderBytesAndClosingBoundary() throws {
        var form = MultipartForm()
        try form.addField("title", value: "Чай")
        try form.addFile("photo", filename: "tea.jpg", contentType: "image/jpeg", data: Data([0, 255]))
        let request = try HTTPRequest<EmptyResponse>.post("images", multipart: form)
        let url = try #require(URL(string: "https://api.example.com/v1"))
        let encoded = try request.urlRequest(relativeTo: url)
        let type = try #require(encoded.value(forHTTPHeaderField: "Content-Type"))
        let prefix = "multipart/form-data; boundary="
        try #require(type.hasPrefix(prefix))
        let boundary = String(type.dropFirst(prefix.count))
        #expect(!boundary.isEmpty)
        var expected = Data("--\(boundary)\r\n".utf8)
        expected.append(Data("Content-Disposition: form-data; name=\"title\"\r\n\r\nЧай\r\n".utf8))
        expected.append(Data("--\(boundary)\r\n".utf8))
        expected.append(Data("Content-Disposition: form-data; name=\"photo\"; filename=\"tea.jpg\"\r\n".utf8))
        expected.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        expected.append(contentsOf: [0, 255])
        expected.append(Data("\r\n--\(boundary)--\r\n".utf8))
        #expect(encoded.httpBody == expected)
    }

    @Test(arguments: ["", "bad\r\nInjected: yes", "a\"b", "a\\b", "a\0b"])
    func invalidDispositionValuesAreRejected(value: String) {
        var form = MultipartForm()
        #expect(throws: NetworkerError.self) { try form.addField(value, value: "text") }
        #expect(throws: NetworkerError.self) { try form.addFile("photo", filename: value, data: Data()) }
    }

    @Test func contentTypeCannotInjectHeaders() {
        var form = MultipartForm()
        #expect(throws: NetworkerError.self) {
            try form.addFile("file", filename: "a", contentType: "text/plain\nX-Test: test", data: Data())
        }
    }

    @Test func emptyFormFailsBeforeCreatingARequest() {
        #expect(throws: NetworkerError.self) {
            try HTTPRequest<EmptyResponse>.post("images", multipart: MultipartForm())
        }
    }

    @Test func conflictingContentTypeHeadersFailBeforeMultipartEncoding() throws {
        var form = MultipartForm()
        try form.addField("name", value: "Tea")
        #expect {
            try HTTPRequest<Data>.post(
                "upload", multipart: form,
                headers: ["Content-Type": "text/plain", "content-type": "image/jpeg"]
            )
        } throws: {
            guard case NetworkerError.invalidHeader = $0 else { return false }
            return true
        }
    }
}
