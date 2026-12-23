import Foundation
import Testing
@testable import HevyKit

@Suite struct HevyClientTests {
    @Test func decodesAWorkoutPage() async throws {
        let transport = FakeTransport { _, _ in
            json(#"{"page": 1, "page_count": 3, "workouts": [\#(Fixture.workout(id: "w1"))]}"#)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        let page = try await client.workouts(page: 1)

        #expect(page.pageCount == 3)
        let workout = try #require(page.items.first)
        #expect(workout.id == "w1")
        #expect(workout.routineID == "routine-1")
        #expect(workout.description == nil)
        // Dates arrive with and without fractional seconds, and with numeric offsets.
        #expect(workout.startTime == HevyDate.parse("2026-12-01T17:00:00Z"))
        #expect(workout.endTime.timeIntervalSince(workout.startTime) > 3900)
        #expect(workout.updatedAt == workout.createdAt)

        let sets = try #require(workout.exercises.first).sets
        #expect(sets.map(\.type) == [.warmup, .normal, .unknown])
        #expect(sets[1].weightKg == 102.5)
        #expect(sets[1].reps == 5)  // sent as 5.0
        #expect(sets[1].rpe == 9.5)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == "/v1/workouts")
        #expect(query(request) == ["page": "1", "pageSize": "10"])
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
    }

    @Test func allWorkoutsWalksEveryPage() async throws {
        let transport = FakeTransport { request, _ in
            let page = query(request)["page"]!
            return json(#"{"page": \#(page), "page_count": 3, "workouts": [\#(Fixture.workout(id: "w\(page)"))]}"#)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        let workouts = try await client.allWorkouts()

        #expect(workouts.map(\.id) == ["w1", "w2", "w3"])
        #expect(await transport.requests.count == 3)
    }

    @Test func anEmptyAccountYieldsNoWorkouts() async throws {
        let transport = FakeTransport { _, _ in json(#"{"page": 1, "page_count": 0, "workouts": []}"#) }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        #expect(try await client.allWorkouts().isEmpty)
        #expect(await transport.requests.count == 1)
    }

    @Test func refreshesOnceAfterA401() async throws {
        let transport = FakeTransport { _, index in
            index == 0 ? json("", status: 401) : json(#"{"workout_count": 42}"#)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        #expect(try await client.workoutCount() == 42)
        let requests = await transport.requests
        #expect(requests.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer token-1", "Bearer token-2"])
    }

    @Test func givesUpAfterASecond401() async throws {
        let transport = FakeTransport { _, _ in json("", status: 401) }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        await #expect(throws: HevyAPIError.unauthorized) { try await client.workoutCount() }
        #expect(await transport.requests.count == 2)
    }

    @Test func sendsAnAPIKeyInItsOwnHeader() async throws {
        let transport = FakeTransport { _, _ in json(#"{"workout_count": 42}"#) }
        let client = HevyClient(transport: transport, apiKey: "key-1")

        #expect(try await client.workoutCount() == 42)
        let request = try #require(await transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "api-key") == "key-1")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func aRejectedAPIKeyIsNotRetried() async throws {
        let transport = FakeTransport { _, _ in json("", status: 401) }
        let client = HevyClient(transport: transport, apiKey: "key-1")

        await #expect(throws: HevyAPIError.unauthorized) { try await client.workoutCount() }
        #expect(await transport.requests.count == 1)
    }

    @Test func mapsRateLimitAndRoutineLimit() async throws {
        let limited = HevyClient(transport: FakeTransport { _, _ in json("", status: 429) }, tokens: StaticToken())
        await #expect(throws: HevyAPIError.rateLimited) { try await limited.workoutCount() }

        let full = HevyClient(
            transport: FakeTransport { _, _ in
                json(#"{"error": "routine-limit-exceeded", "message": "Free accounts are limited to 4 routines."}"#, status: 403)
            },
            tokens: StaticToken()
        )
        let draft = RoutineDraft(title: "Copy", exercises: [])
        await #expect(throws: HevyAPIError.routineLimitExceeded(message: "Free accounts are limited to 4 routines.")) {
            try await full.createRoutine(draft)
        }
    }

    @Test func decodesTheEventFeed() async throws {
        let transport = FakeTransport { _, _ in
            json("""
                {"page": 1, "page_count": 1, "events": [
                  {"type": "deleted", "id": "gone", "deleted_at": "2026-12-02T10:00:00Z"},
                  {"type": "updated", "workout": \(Fixture.workout(id: "w9"))}
                ]}
                """)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())
        let since = try #require(HevyDate.parse("2026-12-01T00:00:00Z"))

        let events = try await client.allWorkoutEvents(since: since)

        #expect(events.count == 2)
        #expect(events[0] == .deleted(id: "gone", deletedAt: HevyDate.parse("2026-12-02T10:00:00Z")))
        guard case .updated(let workout) = events[1] else {
            Issue.record("Expected an updated event")
            return
        }
        #expect(workout.id == "w9")
        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == "/v1/workouts/events")
        #expect(query(request)["since"] == "2026-12-01T00:00:00Z")
    }

    @Test func decodesExerciseTemplatesWithMuscleGroups() async throws {
        let transport = FakeTransport { _, _ in
            json("""
                {"page": 1, "page_count": 1, "exercise_templates": [
                  {"id": "79D0BB3A", "title": "Bench Press (Barbell)", "type": "weight_reps",
                   "primary_muscle_group": "chest", "secondary_muscle_groups": ["triceps", "shoulders"],
                   "equipment": "barbell", "is_custom": false, "thumbnail_url": null},
                  {"id": "custom-1", "title": "Mystery Lift", "type": "weight_reps",
                   "primary_muscle_group": "upper_back", "secondary_muscle_groups": ["a_new_group"],
                   "equipment": "other", "is_custom": true, "thumbnail_url": null}
                ]}
                """)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())

        let templates = try await client.allExerciseTemplates()

        #expect(templates[0].primaryMuscleGroup == .chest)
        #expect(templates[0].secondaryMuscleGroups == [.triceps, .shoulders])
        #expect(templates[1].primaryMuscleGroup == .upperBack)
        #expect(templates[1].secondaryMuscleGroups == [.other])
        #expect(query(try #require(await transport.requests.first))["pageSize"] == "100")
    }

    @Test func createsARoutineCopyWithoutTouchingTheOriginal() async throws {
        let transport = FakeTransport { request, _ in
            #expect(request.httpMethod == "POST")
            #expect(request.url?.path == "/v1/routines")
            return json(#"{"routine": \#(Fixture.routine)}"#, status: 201)
        }
        let client = HevyClient(transport: transport, tokens: StaticToken())
        let original = try HevyDate.makeDecoder().decode(Routine.self, from: Data(Fixture.routine.utf8))

        var draft = RoutineDraft(copyOf: original, title: "Push Day (bench first)")
        draft.exercises[0].sets[1].weightKg = 90
        _ = try await client.createRoutine(draft)

        let body = try #require(await transport.requests.first?.httpBody)
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let routine = try #require(sent["routine"] as? [String: Any])
        #expect(routine["title"] as? String == "Push Day (bench first)")
        // A null folder means "My Routines"; it has to be sent, not left out.
        #expect(routine["folder_id"] is NSNull)

        let exercises = try #require(routine["exercises"] as? [[String: Any]])
        // Exercises are written in index order, whatever order the API returned them in.
        #expect(exercises.map { $0["exercise_template_id"] as? String } == ["79D0BB3A", "93A552C6"])
        #expect(exercises[0]["rest_seconds"] as? Int == 180)
        let notes = try #require(exercises[0]["pinned_notes"] as? [[String: Any]])
        #expect(notes.map { $0["content"] as? String } == ["Pause on the chest."])

        let benchSets = try #require(exercises[0]["sets"] as? [[String: Any]])
        #expect(benchSets.map { $0["type"] as? String } == ["warmup", "normal"])
        #expect(benchSets[1]["weight_kg"] as? Double == 90)
        let pushdownSets = try #require(exercises[1]["sets"] as? [[String: Any]])
        #expect(pushdownSets[0]["reps"] is NSNull)
        let range = try #require(pushdownSets[0]["rep_range"] as? [String: Any])
        #expect(range["start"] as? Int == 10)
        #expect(range["end"] as? Int == 15)
    }
}
