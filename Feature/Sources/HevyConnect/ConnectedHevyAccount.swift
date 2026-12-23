import AuthenticationServices
import HevyKit
import InsightsFeature
import Observation
import SwiftUI

/// A Hevy account connected from outside the Hevy app, in either of two ways:
///
/// - "Connect with Hevy": the system sign-in sheet and a one-time code exchanged through the
///   token broker. The client secret is never in the app. The broker adds it on the server.
/// - A personal API key the person pastes in, which needs no broker but does need Hevy Pro.
///
/// The tokens or the key are kept in the Keychain.
@MainActor
@Observable
public final class ConnectedHevyAccount: HevyAccount {
    public private(set) var status = HevyAccountStatus.signedOut
    public let signInMethods: Set<HevySignInMethod>
    public private(set) var lastError: LocalizedStringResource?
    public let canDisconnect = true
    public private(set) var client: HevyClient?

    /// Presents the system sign-in sheet. Set by `hevySignInPresenter(for:)`.
    var presenter: WebAuthenticationSession?

    private let configuration: HevyConnectConfiguration?
    private let session: AuthSession?
    private let savedKey = KeychainItem<SavedAPIKey>(service: "HevyConnect", account: "hevy-api-key")

    /// - Parameter configuration: Nil when the build has no Hevy app, which leaves only the API key.
    public init(configuration: HevyConnectConfiguration?, store: any TokenStore = KeychainTokenStore()) {
        self.configuration = configuration
        if let configuration {
            session = AuthSession(broker: TokenBroker(baseURL: configuration.tokenBrokerURL), store: store)
            signInMethods = [.hevy, .apiKey]
        } else {
            session = nil
            signInMethods = [.apiKey]
        }
    }

    /// Picks up a sign-in kept from an earlier launch. Call once before showing the feature.
    public func restore() async {
        guard case .signedOut = status else { return }
        if let saved = try? savedKey.load() {
            signedIn(as: saved.username, with: HevyClient(apiKey: saved.key))
        } else if let session, let tokens = try? await session.currentTokens() {
            signedIn(as: tokens.username, with: HevyClient(tokens: session))
        }
    }

    public func connect() async {
        guard let configuration, let session else { return }
        guard let presenter else {
            lastError = "Sign-in could not be shown. Try again."
            return
        }
        status = .connecting
        lastError = nil
        let request = OAuthConfiguration(clientID: configuration.clientID, redirectURI: configuration.redirectURI)
            .authorizationRequest()
        do {
            let callback = try await presenter.authenticate(
                using: request.url, callback: .customScheme(configuration.callbackScheme), additionalHeaderFields: [:]
            )
            let code = try OAuthConfiguration.code(fromCallback: callback, expectedState: request.state)
            let tokens = try await session.signIn(code: code)
            signedIn(as: tokens.username, with: HevyClient(tokens: session))
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // The person closed the sheet. Not a failure worth a message.
            status = .signedOut
        } catch OAuthError.accessDenied {
            status = .signedOut
            lastError = "Hevy did not grant access. Nothing was connected."
        } catch OAuthError.stateMismatch {
            status = .signedOut
            lastError = "The reply from Hevy did not match this sign-in, so it was ignored. Try again."
        } catch {
            status = .signedOut
            lastError = "Could not finish connecting to Hevy. Try again."
        }
    }

    /// Asks Hevy whose key it is before keeping it, so a mistyped key is caught here.
    public func connect(apiKey: String) async {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        status = .connecting
        lastError = nil
        let client = HevyClient(apiKey: key)
        do {
            let username = try await client.userInfo().username
            try savedKey.save(SavedAPIKey(key: key, username: username))
            signedIn(as: username, with: client)
        } catch {
            status = .signedOut
            lastError = switch error {
            case HevyAPIError.unauthorized, HevyAPIError.server(status: 403, _):
                "Hevy did not accept that key. Check that all of it was copied and that your account has Hevy Pro."
            case HevyAPIError.rateLimited:
                "Hevy is limiting requests right now. Try again in a few minutes."
            case is KeychainError:
                "The key works, but it could not be stored on this device. Try again."
            case is URLError:
                "Could not reach Hevy. Check your connection and try again."
            default:
                "Could not finish connecting to Hevy. Try again."
            }
        }
    }

    public func disconnect() async {
        try? savedKey.clear()
        try? await session?.signOut()
        client = nil
        lastError = nil
        status = .signedOut
    }

    private func signedIn(as username: String?, with client: HevyClient) {
        self.client = client
        status = .signedIn(username: username)
    }
}

extension View {
    /// Lets `account` show the system sign-in sheet from this view. Put it on the view that
    /// hosts the feature.
    public func hevySignInPresenter(for account: ConnectedHevyAccount) -> some View {
        modifier(SignInPresenter(account: account))
    }
}

private struct SignInPresenter: ViewModifier {
    let account: ConnectedHevyAccount
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    func body(content: Content) -> some View {
        content.onAppear { account.presenter = webAuthenticationSession }
    }
}
