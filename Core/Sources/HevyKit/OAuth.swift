import Foundation

// Hevy's OAuth flow (https://developers.hevy.com/authentication):
//
//   1. Send the user to https://hevy.com/oauth/authorize?client_id=…&redirect_uri=…&state=…
//   2. Hevy redirects back with ?code=…&state=… (or ?error=access_denied).
//   3. Exchange the code at https://hevy.com/api/token. This needs the client secret.
//
// There is no PKCE and no public-client mode, and the secret may not ship in the app or the
// repo. So steps 3 and every refresh go through a small token broker that holds the secret
// (see backend/token-broker). Scopes are fixed when the app is created in the developer
// portal; they are not part of the authorize URL.

public enum OAuthError: Error, Equatable, Sendable {
    /// The user declined on Hevy's consent screen.
    case accessDenied
    /// The callback's state did not match the one we sent. Possible forgery; discard it.
    case stateMismatch
    case missingCode
    case provider(String)
    /// The broker or Hevy rejected the code or refresh token. The user must sign in again.
    case reauthenticationRequired
    case broker(status: Int)
}

public struct OAuthConfiguration: Sendable, Equatable {
    public var clientID: String
    /// Must match a redirect URI registered on the app in the developer portal.
    public var redirectURI: URL
    public var authorizeEndpoint: URL

    public init(
        clientID: String, redirectURI: URL,
        authorizeEndpoint: URL = URL(string: "https://hevy.com/oauth/authorize")!
    ) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.authorizeEndpoint = authorizeEndpoint
    }

    /// The page to open in the system sign-in sheet, and the state to verify on return.
    public func authorizationRequest(state: String = OAuthConfiguration.randomState()) -> (url: URL, state: String) {
        var components = URLComponents(url: authorizeEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
            URLQueryItem(name: "state", value: state),
        ]
        return (components.url!, state)
    }

    /// Extracts the one-time code from the redirect back to the app.
    public static func code(fromCallback url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let error = value("error") {
            throw error == "access_denied" ? OAuthError.accessDenied : OAuthError.provider(error)
        }
        guard value("state") == expectedState else { throw OAuthError.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw OAuthError.missingCode }
        return code
    }

    public static func randomState() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<4).map { _ in String(generator.next() as UInt64, radix: 36) }.joined()
    }
}

public struct TokenSet: Codable, Sendable, Equatable {
    public var accessToken: String
    /// Single use: each refresh returns a new one and retires this one.
    public var refreshToken: String
    public var expiresAt: Date
    public var userID: String?
    public var username: String?

    public init(
        accessToken: String, refreshToken: String, expiresAt: Date,
        userID: String? = nil, username: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.userID = userID
        self.username = username
    }
}

/// Where tokens are kept between launches. The app backs this with the Keychain.
public protocol TokenStore: Sendable {
    func load() async throws -> TokenSet?
    func save(_ tokens: TokenSet) async throws
    func clear() async throws
}

/// Client for our own token broker, which adds the client secret and forwards to Hevy.
public struct TokenBroker: Sendable {
    private let baseURL: URL
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date

    public init(
        baseURL: URL, transport: any HTTPTransport = URLSession.shared,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.now = now
    }

    public func exchange(code: String) async throws -> TokenSet {
        try await post("token", body: ["code": code])
    }

    public func refresh(refreshToken: String) async throws -> TokenSet {
        try await post("refresh", body: ["refresh_token": refreshToken])
    }

    private func post(_ path: String, body: [String: String]) async throws -> TokenSet {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let response = try await transport.send(request)
        switch response.status {
        case 200..<300:
            break
        case 400, 401, 403:
            throw OAuthError.reauthenticationRequired
        default:
            throw OAuthError.broker(status: response.status)
        }

        struct Body: Decodable {
            let access_token: String
            let refresh_token: String
            let expires_in: Double
            let user_id: String?
            let username: String?
        }
        guard let decoded = try? JSONDecoder().decode(Body.self, from: response.body) else {
            throw OAuthError.broker(status: response.status)
        }
        return TokenSet(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: now().addingTimeInterval(decoded.expires_in),
            userID: decoded.user_id,
            username: decoded.username
        )
    }
}

/// Holds the signed-in user's tokens and refreshes them, one refresh at a time.
///
/// Hevy refresh tokens work once, so two overlapping refreshes would sign the user out.
/// Everything in this process must share one `AuthSession`. A separate process, such as a
/// widget extension, must not refresh on its own.
public actor AuthSession: AccessTokenProvider {
    private let broker: TokenBroker
    private let store: any TokenStore
    private let now: @Sendable () -> Date
    private var cached: TokenSet?
    private var loaded = false
    private var refreshTask: Task<TokenSet, any Error>?

    /// Refresh this long before expiry, so a token does not die mid-request.
    private let expiryMargin: TimeInterval = 60

    public init(
        broker: TokenBroker, store: any TokenStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.broker = broker
        self.store = store
        self.now = now
    }

    public func currentTokens() async throws -> TokenSet? {
        if !loaded {
            cached = try await store.load()
            loaded = true
        }
        return cached
    }

    public func isSignedIn() async -> Bool {
        (try? await currentTokens()) != nil
    }

    /// Completes sign-in with the code from the OAuth callback.
    @discardableResult
    public func signIn(code: String) async throws -> TokenSet {
        let tokens = try await broker.exchange(code: code)
        try await store.save(tokens)
        cached = tokens
        loaded = true
        return tokens
    }

    public func signOut() async throws {
        refreshTask?.cancel()
        refreshTask = nil
        cached = nil
        loaded = true
        try await store.clear()
    }

    public func accessToken() async throws -> String {
        guard let tokens = try await currentTokens() else { throw OAuthError.reauthenticationRequired }
        if tokens.expiresAt > now().addingTimeInterval(expiryMargin) {
            return tokens.accessToken
        }
        return try await refresh(from: tokens).accessToken
    }

    public func refreshedAccessToken(replacing rejected: String) async throws -> String {
        guard let tokens = try await currentTokens() else { throw OAuthError.reauthenticationRequired }
        // Another caller may already have replaced the rejected token.
        if tokens.accessToken != rejected { return tokens.accessToken }
        return try await refresh(from: tokens).accessToken
    }

    private func refresh(from tokens: TokenSet) async throws -> TokenSet {
        if let refreshTask { return try await refreshTask.value }

        let task = Task { [broker, store] in
            var fresh = try await broker.refresh(refreshToken: tokens.refreshToken)
            // Refresh responses omit the user's identity.
            fresh.userID = fresh.userID ?? tokens.userID
            fresh.username = fresh.username ?? tokens.username
            // Save before anyone uses the new access token: the old refresh token is now dead.
            try await store.save(fresh)
            return fresh
        }
        refreshTask = task
        do {
            let fresh = try await task.value
            cached = fresh
            refreshTask = nil
            return fresh
        } catch {
            refreshTask = nil
            if error as? OAuthError == .reauthenticationRequired {
                cached = nil
                try? await store.clear()
            }
            throw error
        }
    }
}
