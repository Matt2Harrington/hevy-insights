import Foundation

public enum HevyAPIError: Error, Equatable, Sendable {
    /// The access token was rejected, even after one refresh.
    case unauthorized
    /// HTTP 429. Hevy sends no Retry-After; limits are fixed 5-minute windows.
    case rateLimited
    /// Free Hevy accounts can hold at most 4 routines.
    case routineLimitExceeded(message: String?)
    case notFound
    case server(status: Int, message: String?)
    case invalidResponse
}

/// Supplies bearer tokens. `AuthSession` is the real implementation.
public protocol AccessTokenProvider: Sendable {
    func accessToken() async throws -> String
    /// Called after the API rejected `rejected` with a 401. Returns a token to retry with.
    func refreshedAccessToken(replacing rejected: String) async throws -> String
}

/// A client for the Hevy public API, authenticated with an OAuth bearer token or a personal API key.
public struct HevyClient: Sendable {
    /// Largest page size for workouts, routines, folders and events.
    public static let maxPageSize = 10
    /// Largest page size for exercise templates.
    public static let maxTemplatePageSize = 100

    private let baseURL: URL
    private let transport: any HTTPTransport
    private let credentials: Credentials

    private enum Credentials {
        case oauth(any AccessTokenProvider)
        case apiKey(String)
    }

    public init(
        baseURL: URL = URL(string: "https://api.hevyapp.com")!,
        transport: any HTTPTransport = URLSession.shared,
        tokens: any AccessTokenProvider
    ) {
        self.baseURL = baseURL
        self.transport = transport
        credentials = .oauth(tokens)
    }

    /// A client for the owner of `apiKey`, the personal key Hevy Pro accounts can create. It acts
    /// as that account, so it must come from the person and never ship in an app.
    public init(
        baseURL: URL = URL(string: "https://api.hevyapp.com")!,
        transport: any HTTPTransport = URLSession.shared,
        apiKey: String
    ) {
        self.baseURL = baseURL
        self.transport = transport
        credentials = .apiKey(apiKey)
    }

    // MARK: Workouts

    public func workouts(page: Int = 1, pageSize: Int = maxPageSize) async throws -> Page<Workout> {
        try await fetchPage("/v1/workouts", itemsKey: "workouts", page: page, pageSize: pageSize)
    }

    /// Every workout on the account, newest first. `progress` reports (pages fetched, total pages).
    public func allWorkouts(
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> [Workout] {
        try await collect(progress: progress) { try await workouts(page: $0) }
    }

    public func workoutCount() async throws -> Int {
        struct Body: Decodable { let workout_count: Int }
        return try await get("/v1/workouts/count", as: Body.self).workout_count
    }

    public func workout(id: String) async throws -> Workout {
        try await get("/v1/workouts/\(id)", as: Workout.self)
    }

    public func workoutEvents(
        since: Date, page: Int = 1, pageSize: Int = maxPageSize
    ) async throws -> Page<WorkoutEvent> {
        try await fetchPage(
            "/v1/workouts/events", itemsKey: "events", page: page, pageSize: pageSize,
            extraQuery: [URLQueryItem(name: "since", value: HevyDate.string(from: since))]
        )
    }

    /// Every update and delete since `since`, newest first. Apply in reverse to replay in order.
    public func allWorkoutEvents(since: Date) async throws -> [WorkoutEvent] {
        try await collect(progress: nil) { try await workoutEvents(since: since, page: $0) }
    }

    // MARK: Routines

    public func routines(page: Int = 1, pageSize: Int = maxPageSize) async throws -> Page<Routine> {
        try await fetchPage("/v1/routines", itemsKey: "routines", page: page, pageSize: pageSize)
    }

    public func allRoutines() async throws -> [Routine] {
        try await collect(progress: nil) { try await routines(page: $0) }
    }

    public func routine(id: String) async throws -> Routine {
        struct Body: Decodable { let routine: Routine }
        return try await get("/v1/routines/\(id)", as: Body.self).routine
    }

    /// Creates a new routine. Throws `routineLimitExceeded` on a free account that already has 4.
    public func createRoutine(_ draft: RoutineDraft) async throws -> Routine {
        struct Body: Decodable { let routine: Routine }
        let data = try await send(method: "POST", path: "/v1/routines", body: try JSONEncoder().encode(draft))
        return try decode(Body.self, from: data).routine
    }

    // MARK: Exercise templates and profile

    public func exerciseTemplates(
        page: Int = 1, pageSize: Int = maxTemplatePageSize
    ) async throws -> Page<ExerciseTemplate> {
        try await fetchPage(
            "/v1/exercise_templates", itemsKey: "exercise_templates", page: page, pageSize: pageSize
        )
    }

    public func allExerciseTemplates() async throws -> [ExerciseTemplate] {
        try await collect(progress: nil) { try await exerciseTemplates(page: $0) }
    }

    public func userInfo() async throws -> UserInfo {
        struct Body: Decodable { let data: UserInfo }
        return try await get("/v1/user/info", as: Body.self).data
    }

    // MARK: Plumbing

    private func collect<Item: Sendable>(
        progress: (@Sendable (Int, Int) -> Void)?,
        fetch: (Int) async throws -> Page<Item>
    ) async throws -> [Item] {
        var items: [Item] = []
        var pageNumber = 1
        var pageCount = 1
        while pageNumber <= pageCount {
            try Task.checkCancellation()
            let page = try await fetch(pageNumber)
            items.append(contentsOf: page.items)
            pageCount = page.pageCount
            progress?(pageNumber, pageCount)
            pageNumber += 1
        }
        return items
    }

    private func fetchPage<Item: Decodable & Sendable>(
        _ path: String, itemsKey: String, page: Int, pageSize: Int,
        extraQuery: [URLQueryItem] = []
    ) async throws -> Page<Item> {
        let query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
        ] + extraQuery
        let data = try await send(method: "GET", path: path, query: query)
        let decoder = HevyDate.makeDecoder()
        decoder.userInfo[PageEnvelope<Item>.itemsKeyInfo] = itemsKey
        do {
            let envelope = try decoder.decode(PageEnvelope<Item>.self, from: data)
            return Page(page: envelope.page, pageCount: envelope.pageCount, items: envelope.items)
        } catch {
            throw HevyAPIError.invalidResponse
        }
    }

    private func get<Body: Decodable>(_ path: String, as type: Body.Type) async throws -> Body {
        try decode(type, from: try await send(method: "GET", path: path))
    }

    private func decode<Body: Decodable>(_ type: Body.Type, from data: Data) throws -> Body {
        do {
            return try HevyDate.makeDecoder().decode(type, from: data)
        } catch {
            throw HevyAPIError.invalidResponse
        }
    }

    private func send(
        method: String, path: String, query: [URLQueryItem] = [], body: Data? = nil
    ) async throws -> Data {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.path = path
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        var response: HTTPResponse
        switch credentials {
        case .apiKey(let key):
            request.setValue(key, forHTTPHeaderField: "api-key")
            response = try await transport.send(request)
        case .oauth(let tokens):
            var token = try await tokens.accessToken()
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            response = try await transport.send(request)
            if response.status == 401 {
                // The token may have expired or been rotated elsewhere. Refresh once, then give up.
                token = try await tokens.refreshedAccessToken(replacing: token)
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                response = try await transport.send(request)
            }
        }

        switch response.status {
        case 200..<300:
            return response.body
        case 401:
            throw HevyAPIError.unauthorized
        case 404:
            throw HevyAPIError.notFound
        case 429:
            throw HevyAPIError.rateLimited
        default:
            let error = try? JSONDecoder().decode(ErrorBody.self, from: response.body)
            if response.status == 403, error?.error == "routine-limit-exceeded" {
                throw HevyAPIError.routineLimitExceeded(message: error?.message)
            }
            throw HevyAPIError.server(status: response.status, message: error?.message ?? error?.error)
        }
    }
}

private struct ErrorBody: Decodable {
    let error: String?
    let message: String?
}

/// `{ "page": 1, "page_count": 5, "<itemsKey>": [...] }`, where the items key differs per endpoint.
private struct PageEnvelope<Item: Decodable>: Decodable {
    static var itemsKeyInfo: CodingUserInfoKey { CodingUserInfoKey(rawValue: "hevy.itemsKey")! }

    let page: Int
    let pageCount: Int
    let items: [Item]

    struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from decoder: any Decoder) throws {
        guard let itemsKey = decoder.userInfo[Self.itemsKeyInfo] as? String else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Missing items key")
            )
        }
        let c = try decoder.container(keyedBy: Key.self)
        page = try c.decode(Int.self, forKey: Key("page"))
        pageCount = try c.decode(Int.self, forKey: Key("page_count"))
        items = try c.decode([Item].self, forKey: Key(itemsKey))
    }
}
