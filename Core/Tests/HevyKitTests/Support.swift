import Foundation
@testable import HevyKit

/// A scripted network. Records every request and answers from `handler`.
actor FakeTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let handler: @Sendable (URLRequest, Int) throws -> HTTPResponse

    /// `handler` receives the request and how many requests came before it.
    init(_ handler: @escaping @Sendable (URLRequest, Int) throws -> HTTPResponse) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let index = requests.count
        requests.append(request)
        return try handler(request, index)
    }
}

struct StaticToken: AccessTokenProvider {
    func accessToken() async throws -> String { "token-1" }
    func refreshedAccessToken(replacing rejected: String) async throws -> String { "token-2" }
}

actor MemoryTokenStore: TokenStore {
    private(set) var tokens: TokenSet?
    private(set) var saveCount = 0

    init(_ tokens: TokenSet? = nil) { self.tokens = tokens }

    func load() async throws -> TokenSet? { tokens }
    func save(_ tokens: TokenSet) async throws {
        self.tokens = tokens
        saveCount += 1
    }
    func clear() async throws { tokens = nil }
}

func json(_ string: String, status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, body: Data(string.utf8))
}

func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
}

enum Fixture {
    // Shaped like the examples in the published OpenAPI spec.
    static func workout(id: String, start: String = "2026-12-01T17:00:00Z") -> String {
        """
        {
          "id": "\(id)",
          "title": "Push Day",
          "routine_id": "routine-1",
          "description": null,
          "start_time": "\(start)",
          "end_time": "2026-12-01T18:05:00.123Z",
          "updated_at": "2026-12-01T18:06:00+00:00",
          "created_at": "2026-12-01T18:06:00Z",
          "media": [],
          "exercises": [
            {
              "index": 0,
              "title": "Bench Press (Barbell)",
              "notes": null,
              "pinned_notes": [],
              "exercise_template_id": "79D0BB3A",
              "superset_id": null,
              "sets": [
                { "index": 0, "type": "warmup", "weight_kg": 60, "reps": 10,
                  "distance_meters": null, "duration_seconds": null, "rpe": null, "custom_metric": null },
                { "index": 1, "type": "normal", "weight_kg": 102.5, "reps": 5.0,
                  "distance_meters": null, "duration_seconds": null, "rpe": 9.5, "custom_metric": null },
                { "index": 2, "type": "myo_rep", "weight_kg": 80, "reps": 12,
                  "distance_meters": null, "duration_seconds": null, "rpe": null, "custom_metric": null }
              ]
            }
          ]
        }
        """
    }

    static let routine = """
        {
          "id": "routine-1",
          "title": "Push Day",
          "folder_id": null,
          "updated_at": "2026-11-01T12:00:00Z",
          "created_at": "2026-10-01T12:00:00Z",
          "exercises": [
            {
              "index": 1,
              "title": "Triceps Pushdown",
              "rest_seconds": 60,
              "notes": null,
              "pinned_notes": [],
              "exercise_template_id": "93A552C6",
              "superset_id": null,
              "sets": [
                { "index": 0, "type": "normal", "weight_kg": 30, "reps": null,
                  "rep_range": { "start": 10, "end": 15 },
                  "distance_meters": null, "duration_seconds": null, "custom_metric": null }
              ]
            },
            {
              "index": 0,
              "title": "Bench Press (Barbell)",
              "rest_seconds": 180,
              "notes": "Pause on the chest.",
              "pinned_notes": [
                { "id": "7c0e5c8e-4c2f-4a59-9b0e-0f6c2a3b4d5e", "content": "Pause on the chest.",
                  "created_at": "2026-10-01T12:00:00.000Z" }
              ],
              "exercise_template_id": "79D0BB3A",
              "superset_id": null,
              "sets": [
                { "index": 0, "type": "warmup", "weight_kg": 60, "reps": 10, "rep_range": null,
                  "distance_meters": null, "duration_seconds": null, "custom_metric": null },
                { "index": 1, "type": "normal", "weight_kg": 100, "reps": 5, "rep_range": null,
                  "distance_meters": null, "duration_seconds": null, "custom_metric": null }
              ]
            }
          ]
        }
        """
}
