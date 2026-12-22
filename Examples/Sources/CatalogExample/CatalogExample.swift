import Foundation
import Networker

@main
struct CatalogExample {
    private enum ExampleError: Error {
        case unexpectedResult(String)
    }

    static func main() async {
        do {
            try await run()
        } catch let error as NetworkerError {
            print(error.localizedDescription)
            exit(EXIT_FAILURE)
        } catch ExampleError.unexpectedResult(let step) {
            print("Unexpected result during \(step).")
            exit(EXIT_FAILURE)
        } catch {
            print("Catalog checks failed.")
            exit(EXIT_FAILURE)
        }
    }

    private nonisolated static func run() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CatalogURLProtocol.self]
        let base = URL(string: "https://catalog.example.com/v1")!
        let client = Networker(
            baseURL: base,
            configuration: configuration,
            includeErrorBody: false
        ) { request in
            var modified = request
            modified.setValue("Catalog", forHTTPHeaderField: "X-Client")
            return modified
        }
        let catalog = Catalog(client: client)

        let matches = try await catalog.search(for: "Tea & coffee")
        guard matches.count == 1, let product = matches.first, product.id == 42 else {
            throw ExampleError.unexpectedResult("search")
        }
        print("GET     Search preserved the ampersand and returned one match.")

        let page = try await catalog.products()
        guard page.value.count == 2, page.value.contains(product), page[header: "X-Page"] == "1" else {
            throw ExampleError.unexpectedResult("catalog loading")
        }
        print("GET     Read two products and the page number from the response.")

        do {
            _ = try await catalog.products(page: 2)
            throw ExampleError.unexpectedResult("rate limiting")
        } catch let error as NetworkerError {
            guard case .statusCodeError(429, nil, _) = error else { throw error }
            guard error[header: "Retry-After"] == "60" else {
                throw ExampleError.unexpectedResult("retry delay")
            }
            print("429     Read Retry-After with error bodies disabled.")
        }

        let favorite = try await catalog.addFavorite(productID: product.id)
        guard favorite.id == 17, favorite.productID == product.id else {
            throw ExampleError.unexpectedResult("favorite creation")
        }
        print("POST    Created a favorite from a JSON request.")

        try await catalog.removeFavorite(id: favorite.id)
        print("DELETE  Accepted an empty 204 response.")

        let label = try await client.data(for: base.appendingPathComponent("labels/42"))
        guard label == Data("Tea tin".utf8) else { throw ExampleError.unexpectedResult("label download") }
        print("GET     Downloaded a label as raw bytes.")

        try await catalog.uploadLabel(label, for: product)
        print("POST    Uploaded a label and product ID as multipart form data.")

        let replacement = Product(id: product.id, title: "Tea set")
        let saved = try await catalog.replace(replacement)
        guard saved == replacement else { throw ExampleError.unexpectedResult("product replacement") }
        print("PUT     Replaced a product with its complete JSON representation.")

        let renamed = try await catalog.rename(id: saved.id, to: "Travel tea set")
        guard renamed == Product(id: saved.id, title: "Travel tea set") else {
            throw ExampleError.unexpectedResult("product rename")
        }
        print("PATCH   Changed only the title with JSON Merge Patch.")

        do {
            try await catalog.removeFavorite(id: 999)
            throw ExampleError.unexpectedResult("missing favorite lookup")
        } catch NetworkerError.statusCodeError(404, _, _) {
            print("404     Handled a missing favorite without logging the response body.")
        }
    }
}
