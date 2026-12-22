import Foundation
import Networker

nonisolated struct Product: Codable, Equatable, Sendable {
    let id: Int
    let title: String
}

nonisolated struct Favorite: Decodable, Sendable {
    let id: Int
    let productID: Int
}

nonisolated struct Catalog: Sendable {
    private struct Selection: Encodable {
        let productID: Int
    }

    let client: any NetworkerProtocol

    func search(for text: String) async throws -> [Product] {
        let query = [URLQueryItem(name: "q", value: text)]
        return try await client.send(.get("products", query: query))
    }

    func products(page: Int = 1) async throws -> HTTPResponse<[Product]> {
        let query = [URLQueryItem(name: "page", value: String(page))]
        return try await client.response(for: .get("products", query: query))
    }

    func replace(_ product: Product) async throws -> Product {
        try await client.send(.put("products/\(product.id)", body: product))
    }

    func rename(id: Int, to title: String) async throws -> Product {
        try await client.send(
            .patch(
                "products/\(id)", body: ["title": title],
                headers: ["Content-Type": "application/merge-patch+json"]
            )
        )
    }

    func addFavorite(productID: Int) async throws -> Favorite {
        try await client.send(.post("favorites", body: Selection(productID: productID)))
    }

    func removeFavorite(id: Int) async throws {
        try await client.send(.delete("favorites/\(id)"))
    }

    func uploadLabel(_ bytes: Data, for product: Product) async throws {
        var form = MultipartForm()
        try form.addField("productID", value: String(product.id))
        try form.addFile("label", filename: "label.txt", contentType: "text/plain", data: bytes)
        try await client.send(.post("labels", multipart: form, as: EmptyResponse.self))
    }
}
