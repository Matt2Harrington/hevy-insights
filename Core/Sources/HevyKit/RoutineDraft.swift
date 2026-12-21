import Foundation

/// The body of `POST /v1/routines`. Creating a routine never changes an existing one.
public struct RoutineDraft: Sendable, Equatable {
    public var title: String
    /// `nil` places the routine in the default "My Routines" folder.
    public var folderID: Int?
    public var notes: String?
    public var exercises: [Exercise]

    public init(title: String, folderID: Int? = nil, notes: String? = nil, exercises: [Exercise]) {
        self.title = title
        self.folderID = folderID
        self.notes = notes
        self.exercises = exercises
    }

    public struct Exercise: Sendable, Equatable {
        public var exerciseTemplateID: String
        public var supersetID: Int?
        public var restSeconds: Int?
        public var pinnedNotes: [String]
        public var sets: [Set]

        public init(
            exerciseTemplateID: String, supersetID: Int? = nil, restSeconds: Int? = nil,
            pinnedNotes: [String] = [], sets: [Set]
        ) {
            self.exerciseTemplateID = exerciseTemplateID
            self.supersetID = supersetID
            self.restSeconds = restSeconds
            self.pinnedNotes = pinnedNotes
            self.sets = sets
        }
    }

    public struct Set: Sendable, Equatable {
        public var type: SetType
        public var weightKg: Double?
        public var reps: Int?
        public var repRange: RepRange?
        public var distanceMeters: Int?
        public var durationSeconds: Int?
        public var customMetric: Double?

        public init(
            type: SetType = .normal, weightKg: Double? = nil, reps: Int? = nil, repRange: RepRange? = nil,
            distanceMeters: Int? = nil, durationSeconds: Int? = nil, customMetric: Double? = nil
        ) {
            self.type = type
            self.weightKg = weightKg
            self.reps = reps
            self.repRange = repRange
            self.distanceMeters = distanceMeters
            self.durationSeconds = durationSeconds
            self.customMetric = customMetric
        }
    }
}

extension RoutineDraft {
    /// A draft with the same content as an existing routine, ready to be modified and posted as a copy.
    public init(copyOf routine: Routine, title: String) {
        self.init(
            title: title,
            folderID: routine.folderID,
            exercises: routine.exercises.sorted { $0.index < $1.index }.map { exercise in
                Exercise(
                    exerciseTemplateID: exercise.exerciseTemplateID,
                    supersetID: exercise.supersetID,
                    restSeconds: exercise.restSeconds,
                    pinnedNotes: (exercise.pinnedNotes ?? []).map(\.content),
                    sets: exercise.sets.sorted { $0.index < $1.index }.map { set in
                        Set(
                            // The API accepts only the four known set types.
                            type: set.type == .unknown ? .normal : set.type,
                            weightKg: set.weightKg,
                            reps: set.reps,
                            repRange: set.repRange,
                            distanceMeters: set.distanceMeters.map { Int($0.rounded()) },
                            durationSeconds: set.durationSeconds.map { Int($0.rounded()) },
                            customMetric: set.customMetric
                        )
                    }
                )
            }
        )
    }
}

// Nullable fields are written as explicit nulls: the API reads a null folder as "My Routines".
extension RoutineDraft: Encodable {
    enum RootKeys: String, CodingKey { case routine }
    enum CodingKeys: String, CodingKey {
        case title, notes, exercises
        case folderID = "folder_id"
    }

    public func encode(to encoder: any Encoder) throws {
        var root = encoder.container(keyedBy: RootKeys.self)
        var c = root.nestedContainer(keyedBy: CodingKeys.self, forKey: .routine)
        try c.encode(title, forKey: .title)
        try c.encode(folderID, forKey: .folderID)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encode(exercises, forKey: .exercises)
    }
}

extension RoutineDraft.Exercise: Encodable {
    enum CodingKeys: String, CodingKey {
        case sets
        case exerciseTemplateID = "exercise_template_id"
        case supersetID = "superset_id"
        case restSeconds = "rest_seconds"
        case pinnedNotes = "pinned_notes"
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(exerciseTemplateID, forKey: .exerciseTemplateID)
        try c.encode(supersetID, forKey: .supersetID)
        try c.encode(restSeconds, forKey: .restSeconds)
        try c.encode(pinnedNotes.map(ExerciseNote.init(content:)), forKey: .pinnedNotes)
        try c.encode(sets, forKey: .sets)
    }
}

extension RoutineDraft.Set: Encodable {
    enum CodingKeys: String, CodingKey {
        case type, reps
        case weightKg = "weight_kg"
        case repRange = "rep_range"
        case distanceMeters = "distance_meters"
        case durationSeconds = "duration_seconds"
        case customMetric = "custom_metric"
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encode(weightKg, forKey: .weightKg)
        try c.encode(reps, forKey: .reps)
        try c.encode(distanceMeters, forKey: .distanceMeters)
        try c.encode(durationSeconds, forKey: .durationSeconds)
        try c.encode(customMetric, forKey: .customMetric)
        try c.encodeIfPresent(repRange, forKey: .repRange)
    }
}
