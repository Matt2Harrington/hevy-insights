import Engine
import Foundation
import HevyKit
import Observation

// What the host app supplies. Inside the Hevy app these wrap the session and health access
// the app already has; the container app uses the HevyConnect and HealthImport modules.

public enum HevyAccountStatus: Equatable, Sendable {
    /// The host has no way to sign in.
    case unavailable
    case signedOut
    case connecting
    case signedIn(username: String?)
}

/// A way to connect a Hevy account.
public enum HevySignInMethod: Sendable {
    /// Hevy's own sign-in page.
    case hevy
    /// A personal API key pasted in by the person. Hevy gives these to Pro accounts.
    case apiKey
}

/// The Hevy account the feature reads from and writes new routines to.
@MainActor
public protocol HevyAccount: AnyObject, Observable {
    var status: HevyAccountStatus { get }
    /// What to offer while signed out. Only `.hevy` unless the host says otherwise.
    var signInMethods: Set<HevySignInMethod> { get }
    /// Why the last attempt to connect failed, in words for the person. Nil after a success.
    var lastError: LocalizedStringResource? { get }
    /// False when the host owns the session, so the feature must not offer to sign out.
    var canDisconnect: Bool { get }
    /// A client for the signed-in account. Nil when signed out.
    var client: HevyClient? { get }
    func connect() async
    /// Connects with a personal API key. Called only when `signInMethods` has `.apiKey`.
    func connect(apiKey: String) async
    /// Signs out and forgets the tokens or key. The feature then deletes the Hevy data it cached.
    func disconnect() async
}

extension HevyAccount {
    public var signInMethods: Set<HevySignInMethod> { [.hevy] }
    public func connect(apiKey: String) async {}
}

public enum RecoveryAccess: Equatable, Sendable {
    /// This device has no health data store.
    case unavailable
    case notRequested
    /// The person has been asked. The system does not reveal whether reading was allowed,
    /// so the only evidence is whether any days come back.
    case requested
}

/// Where sleep, heart rate variability and resting heart rate come from.
/// Health data stays on the device: the feature only ever passes it to the local rules.
@MainActor
public protocol RecoverySource: AnyObject, Observable {
    var access: RecoveryAccess { get }
    func requestAccess() async
    /// One entry per calendar day that has any value, for the `days` up to and including today.
    func dailyHealth(days: Int, endingAt now: Date) async -> [DailyHealth]
}

/// Where logged food comes from. In the container app this is Apple Health, which meal-logging
/// apps write to. Like recovery data, it stays on the device.
///
/// Optional: a host with no food log passes none, and the nutrition parts are left out.
@MainActor
public protocol NutritionSource: AnyObject {
    /// One entry per calendar day with anything logged, for the `days` up to and including today.
    func dailyNutrition(days: Int, endingAt now: Date) async -> [DailyNutrition]
    /// The person's latest body weight. Used only to express protein per kg; nil when unknown.
    func bodyWeightKg() async -> Double?
    /// One entry per calendar day weighed, for the `days` up to and including today. A host that
    /// only knows the latest weight can leave this out.
    func dailyBodyWeight(days: Int, endingAt now: Date) async -> [DailyBodyWeight]
}

extension NutritionSource {
    public func dailyBodyWeight(days: Int, endingAt now: Date) async -> [DailyBodyWeight] { [] }
}

/// A host with no health data to offer. The feature then works from Hevy alone and says so.
@MainActor
@Observable
public final class NoRecoverySource: RecoverySource {
    public let access = RecoveryAccess.unavailable

    public init() {}

    public func requestAccess() async {}
    public func dailyHealth(days: Int, endingAt now: Date) async -> [DailyHealth] { [] }
}

/// A host with no Hevy sign-in. The feature then shows demo data only.
@MainActor
@Observable
public final class NoHevyAccount: HevyAccount {
    public let status = HevyAccountStatus.unavailable
    public let lastError: LocalizedStringResource? = nil
    public let canDisconnect = false
    public let client: HevyClient? = nil

    public init() {}

    public func connect() async {}
    public func disconnect() async {}
}
