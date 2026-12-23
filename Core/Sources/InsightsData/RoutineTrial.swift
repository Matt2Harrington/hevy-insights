import Engine
import Foundation
import HevyKit

/// A routine change that was saved to Hevy, kept so that it can be looked back on.
public struct RoutineTrial: Codable, Sendable, Equatable, Identifiable {
    /// The id of the new routine.
    public let routineID: String
    public let routineTitle: String
    /// What the change was a response to.
    public let kind: Finding.Kind
    public let liftID: String
    public let liftName: String
    public let savedAt: Date

    public var id: String { routineID }

    public init(
        routineID: String, routineTitle: String, kind: Finding.Kind, liftID: String, liftName: String, savedAt: Date
    ) {
        self.routineID = routineID
        self.routineTitle = routineTitle
        self.kind = kind
        self.liftID = liftID
        self.liftName = liftName
        self.savedAt = savedAt
    }

    public init(_ change: RoutineChange, savedAs routine: Routine, at date: Date) {
        self.init(
            routineID: routine.id, routineTitle: routine.title, kind: change.kind, liftID: change.liftID,
            liftName: change.liftName, savedAt: date
        )
    }

    /// How the lift has done since the first workout with the new routine.
    public func review(in workouts: [Workout], histories: [LiftHistory], now: Date) -> ChangeReview {
        ChangeReviewer().review(
            sessions: histories.first { $0.templateID == liftID }?.sessions ?? [],
            workouts: workouts.filter { $0.routineID == routineID }.map(\.startTime), now: now
        )
    }
}

/// Keeps the trials in one JSON file. They come from a Hevy account, so they are deleted with
/// the rest of its data on disconnect.
public actor TrialStore {
    private let directory: URL
    private var file: URL { directory.appendingPathComponent("routine-trials.json") }

    public init(directory: URL) {
        self.directory = directory
    }

    /// Newest first. Empty when there are none, or the file cannot be read.
    public func load() -> [RoutineTrial] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([RoutineTrial].self, from: data)) ?? []
    }

    public func save(_ trials: [RoutineTrial]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(trials).write(to: file, options: .atomic)
    }

    public func deleteAll() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch CocoaError.fileNoSuchFile {
            // Nothing was kept.
        }
    }
}
