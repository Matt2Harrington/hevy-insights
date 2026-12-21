import AuthenticationServices
import HevyKit
import InsightsFeature
import Observation
import SwiftUI

/// A Hevy account connected with "Connect with Hevy": the system sign-in sheet, a one-time
/// code exchanged through the token broker, and tokens kept in the Keychain.
///
/// The client secret is never in the app. The broker adds it on the server.
@MainActor
@Observable
public final class OAuthHevyAccount: HevyAccount {
    public private(set) var status: HevyAccountStatus
    public private(set) var lastError: LocalizedStringResource?
    public let canDisconnect = true
    public private(set) var client: HevyClient?

    /// Presents the system sign-in sheet. Set by `hevySignInPresenter(for:)`.
    var presenter: WebAuthenticationSession?

    private let configuration: HevyConnectConfiguration?
    private let session: AuthSession?

    /// - Parameter configuration: Nil when the build has no Hevy app, which leaves sign-in unavailable.
    public init(configuration: HevyConnectConfiguration?, store: any TokenStore = KeychainTokenStore()) {
        self.configuration = configuration
        if let configuration {
            session = AuthSession(broker: TokenBroker(baseURL: configuration.tokenBrokerURL), store: store)
            status = .signedOut
        } else {
            session = nil
            status = .unavailable
        }
    }

    /// Picks up a sign-in kept from an earlier launch. Call once before showing the feature.
    public func restore() async {
        guard let session, case .signedOut = status else { return }
        if let tokens = try? await session.currentTokens() {
            signedIn(as: tokens.username, with: session)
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
            signedIn(as: tokens.username, with: session)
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

    public func disconnect() async {
        try? await session?.signOut()
        client = nil
        lastError = nil
        status = configuration == nil ? .unavailable : .signedOut
    }

    private func signedIn(as username: String?, with session: AuthSession) {
        client = HevyClient(tokens: session)
        status = .signedIn(username: username)
    }
}

extension View {
    /// Lets `account` show the system sign-in sheet from this view. Put it on the view that
    /// hosts the feature.
    public func hevySignInPresenter(for account: OAuthHevyAccount) -> some View {
        modifier(SignInPresenter(account: account))
    }
}

private struct SignInPresenter: ViewModifier {
    let account: OAuthHevyAccount
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    func body(content: Content) -> some View {
        content.onAppear { account.presenter = webAuthenticationSession }
    }
}
