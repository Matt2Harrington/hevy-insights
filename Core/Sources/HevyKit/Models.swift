import Foundation

// Response types for the Hevy public API (https://developers.hevy.com/docs).
// Field names follow the OpenAPI spec as published on 2026-12-21.

public enum SetType: String, Codable, Sendable {
    case normal, warmup, dropset, failure
    /// A set type this client does not know about.
    case unknown

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SetType(rawValue: raw) ?? .unknown
    }
}

public enum MuscleGroup: String, Codable, Sendable, CaseIterable {
    case abdominals, shoulders, biceps, triceps, forearms, quadriceps, hamstrings
    case calves, glutes, abductors, adductors, lats
    case upperBack = "upper_back"
    case traps
    case lowerBack = "lower_back"
    case chest, cardio, neck
    case fullBody = "full_body"
    case other

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = MuscleGroup(rawValue: raw) ?? .other
    }
}

public struct Workout: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    /// The routine this workout was started from, if any.
    public let routineID: String?
    public let description: String?
    public let startTime: Date
    public let endTime: Date
    public let updatedAt: Date
    public let createdAt: Date
    public let exercises: [WorkoutExercise]

    public init(
        id: String, title: String, routineID: String? = nil, description: String? = nil,
        startTime: Date, endTime: Date, updatedAt: Date, createdAt: Date, exercises: [WorkoutExercise] = []
    ) {
        self.id = id
        self.title = title
        self.routineID = routineID
        self.description = description
        self.startTime = startTime
        self.endTime = endTime
        self.updatedAt = updatedAt
        self.createdAt = createdAt
        self.exercises = exercises
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, exercises
        case routineID = "routine_id"
        case startTime = "start_time"
        case endTime = "end_time"
        case updatedAt = "updated_at"
        case createdAt = "created_at"
    }
}

public struct WorkoutExercise: Codable, Sendable, Equatable {
    public let index: Int
    public let title: String
    public let exerciseTemplateID: String
    public let supersetID: Int?
    public let sets: [WorkoutSet]

    public init(
        index: Int, title: String, exerciseTemplateID: String, supersetID: Int? = nil, sets: [WorkoutSet] = []
    ) {
        self.index = index
        self.title = title
        self.exerciseTemplateID = exerciseTemplateID
        self.supersetID = supersetID
        self.sets = sets
    }

    enum CodingKeys: String, CodingKey {
        case index, title, sets
        case exerciseTemplateID = "exercise_template_id"
        case supersetID = "superset_id"
    }
}

/// A logged set. Sets carry no timestamps, so they cannot be aligned to heart rate.
public struct WorkoutSet: Codable, Sendable, Equatable {
    public let index: Int
    public let type: SetType
    public let weightKg: Double?
    public let reps: Int?
    public let distanceMeters: Double?
    public let durationSeconds: Double?
    public let rpe: Double?
    public let customMetric: Double?

    public init(
        index: Int, type: SetType, weightKg: Double? = nil, reps: Int? = nil, distanceMeters: Double? = nil,
        durationSeconds: Double? = nil, rpe: Double? = nil, customMetric: Double? = nil
    ) {
        self.index = index
        self.type = type
        self.weightKg = weightKg
        self.reps = reps
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.rpe = rpe
        self.customMetric = customMetric
    }

    enum CodingKeys: String, CodingKey {
        case index, type, reps, rpe
        case weightKg = "weight_kg"
        case distanceMeters = "distance_meters"
        case durationSeconds = "duration_seconds"
        case customMetric = "custom_metric"
    }
}

public struct Routine: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let folderID: Int?
    public let updatedAt: Date
    public let createdAt: Date
    public let exercises: [RoutineExercise]

    public init(
        id: String, title: String, folderID: Int? = nil, updatedAt: Date, createdAt: Date,
        exercises: [RoutineExercise] = []
    ) {
        self.id = id
        self.title = title
        self.folderID = folderID
        self.updatedAt = updatedAt
        self.createdAt = createdAt
        self.exercises = exercises
    }

    enum CodingKeys: String, CodingKey {
        case id, title, exercises
        case folderID = "folder_id"
        case updatedAt = "updated_at"
        case createdAt = "created_at"
    }
}

public struct ExerciseNote: Codable, Sendable, Equatable {
    public let content: String

    public init(content: String) {
        self.content = content
    }
}

public struct RoutineExercise: Codable, Sendable, Equatable {
    public let index: Int
    public let title: String
    public let exerciseTemplateID: String
    public let supersetID: Int?
    public let restSeconds: Int?
    public let pinnedNotes: [ExerciseNote]?
    public let sets: [RoutineSet]

    public init(
        index: Int, title: String, exerciseTemplateID: String, supersetID: Int? = nil, restSeconds: Int? = nil,
        pinnedNotes: [ExerciseNote]? = nil, sets: [RoutineSet] = []
    ) {
        self.index = index
        self.title = title
        self.exerciseTemplateID = exerciseTemplateID
        self.supersetID = supersetID
        self.restSeconds = restSeconds
        self.pinnedNotes = pinnedNotes
        self.sets = sets
    }

    enum CodingKeys: String, CodingKey {
        case index, title, sets
        case exerciseTemplateID = "exercise_template_id"
        case supersetID = "superset_id"
        case restSeconds = "rest_seconds"
        case pinnedNotes = "pinned_notes"
    }
}

public struct RepRange: Codable, Sendable, Equatable {
    public var start: Int?
    public var end: Int?

    public init(start: Int?, end: Int?) {
        self.start = start
        self.end = end
    }
}

public struct RoutineSet: Codable, Sendable, Equatable {
    public let index: Int
    public let type: SetType
    public let weightKg: Double?
    public let reps: Int?
    public let repRange: RepRange?
    public let distanceMeters: Double?
    public let durationSeconds: Double?
    public let customMetric: Double?

    public init(
        index: Int, type: SetType, weightKg: Double? = nil, reps: Int? = nil, repRange: RepRange? = nil,
        distanceMeters: Double? = nil, durationSeconds: Double? = nil, customMetric: Double? = nil
    ) {
        self.index = index
        self.type = type
        self.weightKg = weightKg
        self.reps = reps
        self.repRange = repRange
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.customMetric = customMetric
    }

    enum CodingKeys: String, CodingKey {
        case index, type, reps
        case weightKg = "weight_kg"
        case repRange = "rep_range"
        case distanceMeters = "distance_meters"
        case durationSeconds = "duration_seconds"
        case customMetric = "custom_metric"
    }
}

public struct ExerciseTemplate: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    /// For example `weight_reps` or `bodyweight_reps`.
    public let type: String
    public let primaryMuscleGroup: MuscleGroup
    public let secondaryMuscleGroups: [MuscleGroup]
    public let equipment: String?
    public let isCustom: Bool

    public init(
        id: String, title: String, type: String, primaryMuscleGroup: MuscleGroup,
        secondaryMuscleGroups: [MuscleGroup] = [], equipment: String? = nil, isCustom: Bool = false
    ) {
        self.id = id
        self.title = title
        self.type = type
        self.primaryMuscleGroup = primaryMuscleGroup
        self.secondaryMuscleGroups = secondaryMuscleGroups
        self.equipment = equipment
        self.isCustom = isCustom
    }

    enum CodingKeys: String, CodingKey {
        case id, title, type, equipment
        case primaryMuscleGroup = "primary_muscle_group"
        case secondaryMuscleGroups = "secondary_muscle_groups"
        case isCustom = "is_custom"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "unknown"
        primaryMuscleGroup = try c.decodeIfPresent(MuscleGroup.self, forKey: .primaryMuscleGroup) ?? .other
        secondaryMuscleGroups = try c.decodeIfPresent([MuscleGroup].self, forKey: .secondaryMuscleGroups) ?? []
        equipment = try c.decodeIfPresent(String.self, forKey: .equipment)
        isCustom = try c.decodeIfPresent(Bool.self, forKey: .isCustom) ?? false
    }
}

public struct UserInfo: Codable, Sendable, Equatable {
    public let id: String
    public let username: String
    public let name: String?
    public let weightUnit: String?
    public let distanceUnit: String?
    /// Free accounts can hold at most 4 routines, which limits routine copies.
    public let isPro: Bool?

    enum CodingKeys: String, CodingKey {
        case id, username, name
        case weightUnit = "weight_unit"
        case distanceUnit = "distance_unit"
        case isPro = "is_pro"
    }
}

/// One entry of `GET /v1/workouts/events`. The feed is ordered newest first.
public enum WorkoutEvent: Decodable, Sendable, Equatable {
    case updated(Workout)
    case deleted(id: String, deletedAt: Date?)

    enum CodingKeys: String, CodingKey {
        case type, workout, id
        case deletedAt = "deleted_at"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "updated":
            self = .updated(try c.decode(Workout.self, forKey: .workout))
        case "deleted":
            self = .deleted(
                id: try c.decode(String.self, forKey: .id),
                deletedAt: try c.decodeIfPresent(Date.self, forKey: .deletedAt)
            )
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: c, debugDescription: "Unknown workout event type \(type)"
            )
        }
    }
}

/// One page of a paginated list.
public struct Page<Item: Sendable>: Sendable {
    public let page: Int
    public let pageCount: Int
    public let items: [Item]

    public init(page: Int, pageCount: Int, items: [Item]) {
        self.page = page
        self.pageCount = pageCount
        self.items = items
    }
}
