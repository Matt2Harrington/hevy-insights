import Foundation
import HevyKit

/// What "Connect with Hevy" needs: the public client id, where Hevy sends the person back,
/// and the token broker that holds the client secret. None of these is a secret.
public struct HevyConnectConfiguration: Sendable, Equatable {
    public var clientID: String
    /// Registered on the Hevy app: `https://<broker>/oauth/callback`.
    public var redirectURI: URL
    public var tokenBrokerURL: URL
    /// The URL scheme the broker hands the sign-in back to.
    public var callbackScheme: String

    public init(clientID: String, redirectURI: URL, tokenBrokerURL: URL, callbackScheme: String) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.tokenBrokerURL = tokenBrokerURL
        self.callbackScheme = callbackScheme
    }

    /// Reads `HevyClientID`, `HevyRedirectURI`, `HevyTokenBrokerURL` and `HevyCallbackScheme`
    /// from Info.plist. Nil when any is missing, which means sign-in is not set up in this build.
    public static func fromInfoPlist(of bundle: Bundle = .main) -> HevyConnectConfiguration? {
        func value(_ key: String) -> String? {
            let string = (bundle.object(forInfoDictionaryKey: key) as? String)?.trimmingCharacters(in: .whitespaces)
            return string?.isEmpty == false ? string : nil
        }
        guard
            let clientID = value("HevyClientID"),
            let redirectURI = value("HevyRedirectURI").flatMap(URL.init(string:)),
            let brokerURL = value("HevyTokenBrokerURL").flatMap(URL.init(string:)),
            let scheme = value("HevyCallbackScheme")
        else { return nil }
        return HevyConnectConfiguration(
            clientID: clientID, redirectURI: redirectURI, tokenBrokerURL: brokerURL, callbackScheme: scheme
        )
    }
}
