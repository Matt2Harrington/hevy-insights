import Engine
import Foundation
import HevyKit

let day: TimeInterval = 86_400
/// A fixed "now" on a whole second, so it survives a trip through an ISO 8601 string.
let now = Date(timeIntervalSince1970: 1_800_000_000)

func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * day) }

/// A scripted network. Records every request and answers from `handler`.
actor FakeTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> HTTPResponse

    init(_ handler: @escaping @Sendable (URLRequest) throws -> HTTPResponse) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        return try handler(request)
    }

    var paths: [String] { requests.compactMap { $0.url?.path } }
}

struct StaticToken: AccessTokenProvider {
    func accessToken() async throws -> String { "token-1" }
    func refreshedAccessToken(replacing rejected: String) async throws -> String { "token-2" }
}

func query(_ request: URLRequest) -> [String: String] {
    let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
}

/// Response bodies shaped like the Hevy API's.
enum API {
    static func iso(_ date: Date) -> String { date.formatted(.iso8601) }

    static func page(_ key: String, _ items: [String], page: Int = 1, of pageCount: Int = 1) -> HTTPResponse {
        let body = #"{"page": \#(page), "page_count": \#(pageCount), "\#(key)": [\#(items.joined(separator: ","))]}"#
        return HTTPResponse(status: 200, body: Data(body.utf8))
    }

    static func workout(id: String, start: Date, title: String = "Push Day") -> String {
        """
        {
          "id": "\(id)", "title": "\(title)", "routine_id": "routine-1", "description": null,
          "start_time": "\(iso(start))", "end_time": "\(iso(start.addingTimeInterval(3_600)))",
          "updated_at": "\(iso(start.addingTimeInterval(3_660)))", "created_at": "\(iso(start.addingTimeInterval(3_660)))",
          "exercises": [
            { "index": 0, "title": "Bench Press (Barbell)", "exercise_template_id": "bench", "superset_id": null,
              "sets": [
                { "index": 0, "type": "warmup", "weight_kg": 60, "reps": 10,
                  "distance_meters": null, "duration_seconds": null, "rpe": null, "custom_metric": null },
                { "index": 1, "type": "myo_rep", "weight_kg": 102.5, "reps": 5,
                  "distance_meters": null, "duration_seconds": null, "rpe": 9.5, "custom_metric": null }
              ] }
          ]
        }
        """
    }

    static func updated(_ workout: String) -> String { #"{"type": "updated", "workout": \#(workout)}"# }

    static func deleted(id: String) -> String {
        #"{"type": "deleted", "id": "\#(id)", "deleted_at": "\#(iso(now))"}"#
    }

    static let routine = """
        {
          "id": "routine-1", "title": "Push Day", "folder_id": null,
          "updated_at": "2026-11-01T12:00:00Z", "created_at": "2026-10-01T12:00:00Z",
          "exercises": [
            { "index": 0, "title": "Bench Press (Barbell)", "rest_seconds": 180,
              "pinned_notes": [{ "content": "Pause on the chest." }],
              "exercise_template_id": "bench", "superset_id": null,
              "sets": [
                { "index": 0, "type": "normal", "weight_kg": 100, "reps": null, "rep_range": { "start": 4, "end": 6 },
                  "distance_meters": null, "duration_seconds": null, "custom_metric": null }
              ] }
          ]
        }
        """

    static let template = """
        {"id": "bench", "title": "Bench Press (Barbell)", "type": "weight_reps", "primary_muscle_group": "chest",
         "secondary_muscle_groups": ["triceps", "shoulders"], "equipment": "barbell", "is_custom": false}
        """
}

// Models built in code, the way fixtures and previews build them.

func workout(
    _ id: String, daysAgo days: Double, routineID: String? = nil, _ exercises: [WorkoutExercise] = []
) -> Workout {
    let start = daysAgo(days)
    let end = start.addingTimeInterval(3_600)
    return Workout(
        id: id, title: "Workout", routineID: routineID, startTime: start, endTime: end, updatedAt: end,
        createdAt: end, exercises: exercises
    )
}

func exercise(_ templateID: String, _ title: String, index: Int = 0, _ sets: [WorkoutSet]) -> WorkoutExercise {
    WorkoutExercise(index: index, title: title, exerciseTemplateID: templateID, sets: sets)
}

func set(_ index: Int, _ weightKg: Double?, _ reps: Int?, _ type: SetType = .normal) -> WorkoutSet {
    WorkoutSet(index: index, type: type, weightKg: weightKg, reps: reps)
}

func routine(
    _ id: String, _ title: String, updatedDaysAgo days: Double = 100, _ exercises: [RoutineExercise]
) -> Routine {
    Routine(id: id, title: title, updatedAt: daysAgo(days), createdAt: daysAgo(200), exercises: exercises)
}

func routineExercise(
    _ templateID: String, _ title: String, index: Int = 0, rest: Int? = nil, _ sets: [RoutineSet]
) -> RoutineExercise {
    RoutineExercise(index: index, title: title, exerciseTemplateID: templateID, restSeconds: rest, sets: sets)
}

func routineSet(
    _ index: Int, _ weightKg: Double?, _ reps: Int?, _ type: SetType = .normal, range: RepRange? = nil
) -> RoutineSet {
    RoutineSet(index: index, type: type, weightKg: weightKg, reps: reps, repRange: range)
}

func template(_ id: String, _ primary: MuscleGroup) -> ExerciseTemplate {
    ExerciseTemplate(id: id, title: id, type: "weight_reps", primaryMuscleGroup: primary)
}

/// A fresh directory path for one test. Nothing is created until something is saved.
func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("insights-data-tests-\(UUID().uuidString)")
}
