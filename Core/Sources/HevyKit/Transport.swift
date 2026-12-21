import Foundation

public struct HTTPResponse: Sendable {
    public let status: Int
    public let body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

/// The network seam. Tests supply a fake; the app uses `URLSession`.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

extension URLSession: HTTPTransport {
    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HevyAPIError.invalidResponse }
        return HTTPResponse(status: http.statusCode, body: data)
    }
}

enum HevyDate {
    /// Hevy timestamps are ISO 8601, with or without fractional seconds.
    static func parse(_ string: String) -> Date? {
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
            return date
        }
        return try? Date.ISO8601FormatStyle().parse(string)
    }

    static func string(from date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parse(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Not an ISO 8601 date: \(string)"
                )
            }
            return date
        }
        return decoder
    }
}
