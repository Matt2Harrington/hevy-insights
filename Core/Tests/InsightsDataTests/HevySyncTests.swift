import Foundation
import HevyKit
import InsightsData
import Testing

/// Collects progress reports from a `@Sendable` callback.
private final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var reported: [Double] = []

    func record(_ value: Double) { lock.withLock { reported.append(value) } }
    var values: [Double] { lock.withLock { reported } }
}

@Suite struct HevySyncTests {
    private func cached(syncedAt: Date, templates: [ExerciseTemplate], templatesSyncedAt: Date? = nil) -> HevySnapshot {
        HevySnapshot(
            workouts: [workout("keep", daysAgo: 2), workout("edit", daysAgo: 3), workout("gone", daysAgo: 4)],
            routines: [routine("stale-routine", "Old", [])],
            templates: templates, syncedAt: syncedAt, templatesSyncedAt: templatesSyncedAt
        )
    }

    /// Answers the endpoints an update needs: no events, one routine, one template.
    private static func quietAccount(_ request: URLRequest) -> HTTPResponse {
        switch request.url?.path {
        case "/v1/workouts/events": API.page("events", [])
        case "/v1/routines": API.page("routines", [API.routine])
        case "/v1/exercise_templates": API.page("exercise_templates", [API.template])
        default: HTTPResponse(status: 404, body: Data())
        }
    }

    @Test func theFirstSyncFetchesEverythingAndSavesIt() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let transport = FakeTransport { request in
            switch request.url?.path {
            case "/v1/workouts":
                // Two pages, deliberately not in date order.
                query(request)["page"] == "1"
                    ? API.page("workouts", [API.workout(id: "older", start: daysAgo(9))], page: 1, of: 2)
                    : API.page("workouts", [API.workout(id: "newer", start: daysAgo(2))], page: 2, of: 2)
            case "/v1/routines": API.page("routines", [API.routine])
            case "/v1/exercise_templates": API.page("exercise_templates", [API.template])
            default: HTTPResponse(status: 404, body: Data())
            }
        }
        let cache = SnapshotCache(directory: directory)
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)
        let progress = ProgressLog()

        let snapshot = try await sync.sync(now: now) { progress.record($0) }

        #expect(snapshot.workouts.map(\.id) == ["newer", "older"])
        #expect(snapshot.workouts[1].startTime == daysAgo(9))
        #expect(snapshot.workouts[0].exercises[0].sets.map(\.type) == [.warmup, .unknown])
        #expect(snapshot.routines.map(\.id) == ["routine-1"])
        #expect(snapshot.templates.map(\.primaryMuscleGroup) == [.chest])
        #expect(snapshot.syncedAt == now)
        #expect(snapshot.templatesSyncedAt == now)
        #expect(await transport.paths == ["/v1/workouts", "/v1/workouts", "/v1/routines", "/v1/exercise_templates"])

        // What came from the API survives the cache's own encoding.
        #expect(await cache.load() == snapshot)

        let values = progress.values
        #expect(values.first == 0)
        #expect(values.last == 1)
        #expect(values.count == 4)
        #expect(values == values.sorted())
    }

    @Test func anEmptyAccountStillFinishes() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let transport = FakeTransport { request in
            let key = request.url?.lastPathComponent ?? ""
            return API.page(key, [], page: 1, of: 0)
        }
        let sync = HevySync(
            client: HevyClient(transport: transport, tokens: StaticToken()), cache: SnapshotCache(directory: directory)
        )
        let progress = ProgressLog()

        let snapshot = try await sync.sync(now: now) { progress.record($0) }

        #expect(snapshot == HevySnapshot(workouts: [], routines: [], templates: [], syncedAt: now))
        #expect(progress.values == [0, 1])
    }

    @Test func aLaterSyncReadsTheChangeFeedSinceTheLastOne() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        let before = cached(syncedAt: daysAgo(1), templates: [template("bench", .chest)])
        try await cache.save(before)
        let transport = FakeTransport { request in
            switch request.url?.path {
            case "/v1/workouts/events":
                // Newest first, as the feed sends them.
                API.page("events", [
                    API.updated(API.workout(id: "new", start: daysAgo(0.25))),
                    API.deleted(id: "gone"),
                    API.updated(API.workout(id: "edit", start: daysAgo(3), title: "Edited")),
                ])
            case "/v1/routines": API.page("routines", [API.routine])
            default: HTTPResponse(status: 404, body: Data())
            }
        }
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)

        let snapshot = try await sync.sync(now: now)

        #expect(snapshot.workouts.map(\.id) == ["new", "keep", "edit"])
        #expect(snapshot.workouts[2].title == "Edited")
        #expect(snapshot.routines.map(\.id) == ["routine-1"])
        #expect(snapshot.templates == before.templates)
        #expect(snapshot.templatesSyncedAt == daysAgo(1))
        #expect(snapshot.syncedAt == now)
        #expect(await cache.load() == snapshot)

        // No full fetch and no templates: only the feed and the routines.
        let requests = await transport.requests
        #expect(requests.map { $0.url?.path } == ["/v1/workouts/events", "/v1/routines"])
        // Asked from a little before the last sync, in case the device clock runs ahead of Hevy's.
        #expect(query(requests[0])["since"] == API.iso(daysAgo(1).addingTimeInterval(-HevySync.feedOverlap)))
    }

    @Test func templatesOlderThanAWeekAreFetchedAgain() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        // Synced yesterday, but the templates are from eight days ago.
        try await cache.save(
            cached(syncedAt: daysAgo(1), templates: [template("old-template", .other)], templatesSyncedAt: daysAgo(8))
        )
        let transport = FakeTransport(HevySyncTests.quietAccount)
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)

        let snapshot = try await sync.sync(now: now)

        #expect(snapshot.templates.map(\.id) == ["bench"])
        #expect(snapshot.templatesSyncedAt == now)
        #expect(await transport.paths.contains("/v1/exercise_templates"))
    }

    @Test func templatesWithinAWeekAreKept() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        try await cache.save(
            cached(syncedAt: daysAgo(1), templates: [template("old-template", .other)], templatesSyncedAt: daysAgo(6))
        )
        let transport = FakeTransport(HevySyncTests.quietAccount)
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)

        let snapshot = try await sync.sync(now: now)

        #expect(snapshot.templates.map(\.id) == ["old-template"])
        #expect(snapshot.templatesSyncedAt == daysAgo(6))
        #expect(await transport.paths.contains("/v1/exercise_templates") == false)
    }

    @Test func aCacheWithNoTemplatesFetchesThem() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        try await cache.save(cached(syncedAt: daysAgo(1), templates: []))
        let transport = FakeTransport(HevySyncTests.quietAccount)
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)

        let snapshot = try await sync.sync(now: now)

        #expect(snapshot.templates.map(\.id) == ["bench"])
    }

    @Test func aFailedSyncLeavesTheCacheAsItWas() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = SnapshotCache(directory: directory)
        let before = cached(syncedAt: daysAgo(1), templates: [template("bench", .chest)])
        try await cache.save(before)
        let transport = FakeTransport { request in
            request.url?.path == "/v1/routines"
                ? HTTPResponse(status: 429, body: Data())
                : API.page("events", [API.deleted(id: "gone")])
        }
        let sync = HevySync(client: HevyClient(transport: transport, tokens: StaticToken()), cache: cache)

        await #expect(throws: HevyAPIError.rateLimited) { try await sync.sync(now: now) }

        #expect(await cache.load() == before)
    }
}
