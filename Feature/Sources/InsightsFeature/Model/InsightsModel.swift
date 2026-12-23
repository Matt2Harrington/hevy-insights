import DemoData
import Engine
import Foundation
import HevyKit
import InsightsData
import Observation

/// The feature's state. The host creates one and keeps it for as long as the feature is on screen.
///
/// With a signed-in Hevy account it shows that account's history; otherwise, or when the
/// person asks for it, it shows demo data through the same rules.
@MainActor
@Observable
public final class InsightsModel {
    enum Activity: Equatable {
        case idle
        case loading
        /// 0 to 1 while a first full history is being fetched.
        case syncing(progress: Double)
    }

    enum SaveOutcome: Equatable {
        case saved(title: String)
        case failed(LocalizedStringResource)
    }

    let hevy: any HevyAccount
    let recovery: any RecoverySource
    /// Nil when the host has no food log to offer.
    let nutrition: (any NutritionSource)?

    private(set) var content: InsightsContent?
    private(set) var activity = Activity.idle
    /// Why the last sync failed. The last good data stays on screen.
    private(set) var syncError: LocalizedStringResource?

    /// Show demo data even while an account is connected.
    var prefersDemo: Bool {
        didSet {
            defaults.set(prefersDemo, forKey: Keys.prefersDemo)
            rebuild()
        }
    }

    /// The routine the person chose as today's session. Nil means the app's guess.
    var plannedRoutineID: String? {
        didSet { rebuild() }
    }

    /// New medals to show over everything else. The view clears it when it has been seen.
    var medalMoment: MedalMoment?

    private let cache: SnapshotCache
    private let trialStore: TrialStore
    private let defaults: UserDefaults
    private let now: () -> Date
    private var snapshot: HevySnapshot?
    private var healthDays: [DailyHealth] = []
    private var nutritionDays: [DailyNutrition] = []
    private var bodyWeightKg: Double?
    private var bodyWeights: [DailyBodyWeight] = []
    private var trials: [RoutineTrial] = []
    private var lastSynced: Date?
    private var hasStarted = false

    private enum Keys {
        static let prefersDemo = "insights.prefersDemo"
        static let weightUnit = "insights.weightUnit"
        static let distanceUnit = "insights.distanceUnit"
        /// Medals from workouts up to this moment have been seen.
        static let medalsSeenUntil = "insights.medalsSeenUntil"
        static let demoMedalSeen = "insights.demoMedalSeen"
    }

    /// - Parameters:
    ///   - nutrition: Where logged food comes from. Leave out when the host has none.
    ///   - storageDirectory: Where the Hevy history is cached between launches. Deleted on disconnect.
    public init(
        hevy: any HevyAccount,
        recovery: any RecoverySource,
        nutrition: (any NutritionSource)? = nil,
        storageDirectory: URL = URL.applicationSupportDirectory.appending(path: "Insights", directoryHint: .isDirectory),
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.hevy = hevy
        self.recovery = recovery
        self.nutrition = nutrition
        self.cache = SnapshotCache(directory: storageDirectory)
        self.trialStore = TrialStore(directory: storageDirectory)
        self.defaults = defaults
        self.now = now
        self.prefersDemo = defaults.bool(forKey: Keys.prefersDemo)
    }

    var isSignedIn: Bool {
        if case .signedIn = hevy.status { true } else { false }
    }

    /// True while the numbers on screen are made up.
    var showsDemo: Bool { !isSignedIn || prefersDemo }

    // MARK: Loading

    /// Loads what is cached, then syncs. Safe to call every time the feature appears.
    public func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        await reload()
    }

    public func reload() async {
        guard isSignedIn else {
            rebuild()
            return
        }
        if content == nil { activity = .loading }
        if snapshot == nil {
            snapshot = await cache.load()
            trials = await trialStore.load()
        }
        await readHealth()
        rebuild()
        await sync()
    }

    /// Syncs again on coming back to the app, so a workout just finished is there. Does nothing
    /// within ten minutes of the last sync, or before the first.
    public func refreshIfStale() async {
        guard isSignedIn, activity == .idle, let lastSynced, now().timeIntervalSince(lastSynced) > 600 else { return }
        await reload()
    }

    private func sync() async {
        guard let client = hevy.client else { return }
        activity = .syncing(progress: 0)
        do {
            snapshot = try await HevySync(client: client, cache: cache).sync(now: now()) { [weak self] progress in
                Task { @MainActor in self?.report(progress) }
            }
            syncError = nil
            lastSynced = now()
            if let info = try? await client.userInfo() {
                defaults.set(WeightUnit(hevy: info.weightUnit).rawValue, forKey: Keys.weightUnit)
                defaults.set(DistanceUnit(hevy: info.distanceUnit).rawValue, forKey: Keys.distanceUnit)
            }
        } catch HevyAPIError.unauthorized, OAuthError.reauthenticationRequired {
            syncError = "Hevy no longer accepts this connection. Disconnect and connect again."
        } catch HevyAPIError.rateLimited {
            syncError = "Hevy is limiting requests right now. Try again in a few minutes."
        } catch {
            syncError = "Could not reach Hevy. Showing the last synced data."
        }
        activity = .idle
        rebuild()
        if syncError == nil { celebrateNewMedals() }
    }

    // MARK: New medals

    /// Shows the medals from workouts done since the last look. The first sync of an account only
    /// notes where its history ends: years of medals at once would mean nothing.
    private func celebrateNewMedals() {
        guard !showsDemo, let content, let latest = snapshot?.workouts.map(\.startTime).max() else { return }
        defer { defaults.set(latest, forKey: Keys.medalsSeenUntil) }
        guard let seen = defaults.object(forKey: Keys.medalsSeenUntil) as? Date else { return }
        medalMoment = MedalMoment(Self.earned(content) { $0 > seen }, isDemo: false) ?? medalMoment
    }

    /// The demo has no new workouts, so its latest medals are shown the first time the case is opened.
    func celebrateDemoMedals() {
        guard showsDemo, !defaults.bool(forKey: Keys.demoMedalSeen), let content,
            let latest = content.medals.first?.mark.date
        else { return }
        defaults.set(true, forKey: Keys.demoMedalSeen)
        medalMoment = MedalMoment(Self.earned(content) { $0 == latest }, isDemo: true)
    }

    /// Records and milestones from the workouts at the dates asked for.
    private static func earned(_ content: InsightsContent, on isWanted: (Date) -> Bool) -> [EarnedMedal] {
        content.medals.filter { isWanted($0.mark.date) }.map(EarnedMedal.init)
            + content.milestones.filter { isWanted($0.milestone.date) }.map(EarnedMedal.init)
    }

    private func report(_ progress: Double) {
        if case .syncing = activity { activity = .syncing(progress: progress) }
    }

    /// Correlations look back over the longest stretch of any rule. One more day covers the
    /// food eaten the day before the first of them.
    private func readHealth() async {
        let days = CorrelationAnalysis.Settings().windowDays + 1
        healthDays = await recovery.dailyHealth(days: days, endingAt: now())
        nutritionDays = await nutrition?.dailyNutrition(days: days, endingAt: now()) ?? []
        bodyWeightKg = await nutrition?.bodyWeightKg()
        bodyWeights = await nutrition?.dailyBodyWeight(days: days, endingAt: now()) ?? []
    }

    private func rebuild() {
        let date = now()
        if showsDemo {
            Format.weightUnit = .kilograms
            Format.distanceUnit = .kilometers
            let health = DemoDay.health(now: date)
            content = InsightsAnalysis.make(
                snapshot: DemoHevy.snapshot(now: date), lastNight: health.lastNight, history: health.history,
                nutrition: DemoDay.nutrition(now: date), bodyWeightKg: DemoDay.bodyWeightKg,
                bodyWeights: DemoDay.bodyWeights(now: date), trials: DemoHevy.trials(now: date),
                plannedRoutineID: plannedRoutineID ?? DemoHevy.plannedRoutineID, isDemo: true, now: date
            )
        } else if let snapshot {
            Format.weightUnit = defaults.string(forKey: Keys.weightUnit).flatMap(WeightUnit.init(rawValue:)) ?? .kilograms
            Format.distanceUnit = defaults.string(forKey: Keys.distanceUnit).flatMap(DistanceUnit.init(rawValue:)) ?? .kilometers
            // Today's entry is "last night"; everything before it is the baseline.
            let calendar = Calendar.current
            let lastNight = healthDays.first { calendar.isDate($0.date, inSameDayAs: date) }
            let history = healthDays.filter { $0.date < calendar.startOfDay(for: date) }
            content = InsightsAnalysis.make(
                snapshot: snapshot, lastNight: lastNight, history: history,
                nutrition: nutritionDays, bodyWeightKg: bodyWeightKg, bodyWeights: bodyWeights, trials: trials,
                weightStepKg: Format.weightStepKg,
                milestoneRules: Format.weightUnit == .pounds ? .pounds : .kilograms,
                plannedRoutineID: plannedRoutineID, isDemo: false, now: date
            )
        } else {
            content = nil
        }
    }

    // MARK: Connections

    func connectHevy() async {
        await hevy.connect()
        plannedRoutineID = nil
        await reload()
    }

    func connectHevy(apiKey: String) async {
        await hevy.connect(apiKey: apiKey)
        guard isSignedIn else { return }
        plannedRoutineID = nil
        await reload()
    }

    /// Signs out and deletes every piece of Hevy data kept on this device.
    func disconnectHevy() async {
        await hevy.disconnect()
        try? await cache.deleteAll()
        try? await trialStore.deleteAll()
        trials = []
        lastSynced = nil
        medalMoment = nil
        defaults.removeObject(forKey: Keys.medalsSeenUntil)
        defaults.removeObject(forKey: Keys.weightUnit)
        defaults.removeObject(forKey: Keys.distanceUnit)
        snapshot = nil
        syncError = nil
        plannedRoutineID = nil
        rebuild()
    }

    func requestHealthAccess() async {
        await recovery.requestAccess()
        await readHealth()
        rebuild()
    }

    /// How many days of health data came back. Zero after asking means none was shared or recorded.
    var healthDayCount: Int { healthDays.count }

    /// How many days of logged food came back.
    var nutritionDayCount: Int { nutritionDays.count }

    // MARK: Actions

    /// Writes the change to Hevy as a new routine. The routine it was copied from is not touched.
    func save(_ change: RoutineChange) async -> SaveOutcome {
        guard !showsDemo, let client = hevy.client else {
            return .failed("Connect your Hevy account to save routines.")
        }
        do {
            let routine = try await client.createRoutine(change.draft)
            snapshot?.routines.append(routine)
            trials.append(RoutineTrial(change, savedAs: routine, at: now()))
            // The routine is in Hevy either way; at worst it is not followed after a relaunch.
            try? await trialStore.save(trials)
            rebuild()
            return .saved(title: routine.title)
        } catch HevyAPIError.routineLimitExceeded {
            return .failed("Your Hevy plan has reached its routine limit. Delete a routine in Hevy or upgrade, then try again.")
        } catch HevyAPIError.unauthorized, OAuthError.reauthenticationRequired {
            return .failed("Hevy no longer accepts this connection. Disconnect and connect again.")
        } catch {
            return .failed("Hevy did not accept the routine. Nothing was changed. Try again.")
        }
    }

    /// Forgets a saved change. The routine stays in Hevy.
    func stopFollowing(_ id: TrialReport.ID) async {
        trials.removeAll { $0.id == id }
        try? await trialStore.save(trials)
        rebuild()
    }
}
