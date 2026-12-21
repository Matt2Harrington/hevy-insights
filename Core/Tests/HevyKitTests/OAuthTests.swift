import Foundation
import Testing
@testable import HevyKit

@Suite struct OAuthTests {
    let config = OAuthConfiguration(
        clientID: "client-123",
        redirectURI: URL(string: "https://broker.example/oauth/callback")!
    )
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func buildsTheAuthorizeURL() throws {
        let request = config.authorizationRequest(state: "abc")
        let components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))

        #expect(components.host == "hevy.com")
        #expect(components.path == "/oauth/authorize")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        #expect(items == [
            "client_id": "client-123",
            "redirect_uri": "https://broker.example/oauth/callback",
            "state": "abc",
        ])
    }

    @Test func randomStatesDiffer() {
        let a = OAuthConfiguration.randomState()
        let b = OAuthConfiguration.randomState()
        #expect(a != b)
        #expect(a.count >= 20)
    }

    @Test func readsTheCodeFromTheCallback() throws {
        let url = URL(string: "liftapp://oauth/callback?code=AUTH&state=abc")!
        #expect(try OAuthConfiguration.code(fromCallback: url, expectedState: "abc") == "AUTH")
    }

    @Test func rejectsABadCallback() {
        #expect(throws: OAuthError.stateMismatch) {
            try OAuthConfiguration.code(
                fromCallback: URL(string: "liftapp://oauth/callback?code=AUTH&state=other")!, expectedState: "abc")
        }
        #expect(throws: OAuthError.accessDenied) {
            try OAuthConfiguration.code(
                fromCallback: URL(string: "liftapp://oauth/callback?error=access_denied&state=abc")!, expectedState: "abc")
        }
        #expect(throws: OAuthError.missingCode) {
            try OAuthConfiguration.code(
                fromCallback: URL(string: "liftapp://oauth/callback?state=abc")!, expectedState: "abc")
        }
    }

    @Test func signInExchangesTheCodeThroughTheBroker() async throws {
        let transport = FakeTransport { request, _ in
            #expect(request.url?.absoluteString == "https://broker.example/token")
            #expect(request.httpMethod == "POST")
            return json("""
                {"access_token": "a1", "token_type": "Bearer", "expires_in": 3600, "refresh_token": "r1",
                 "user_id": "user-1", "username": "jane_lifts", "profile_pic": null}
                """)
        }
        let store = MemoryTokenStore()
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport, now: { t0 }),
            store: store, now: { t0 }
        )

        let tokens = try await session.signIn(code: "AUTH")

        #expect(tokens.accessToken == "a1")
        #expect(tokens.expiresAt == t0.addingTimeInterval(3600))
        #expect(tokens.username == "jane_lifts")
        #expect(await store.tokens == tokens)
        let body = try #require(await transport.requests.first?.httpBody)
        #expect(try JSONDecoder().decode([String: String].self, from: body) == ["code": "AUTH"])
        // No client secret ever leaves the app: the broker adds it.
        #expect(!String(decoding: body, as: UTF8.self).contains("secret"))
    }

    @Test func aValidTokenIsReusedWithoutRefreshing() async throws {
        let transport = FakeTransport { _, _ in json("", status: 500) }
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport),
            store: MemoryTokenStore(TokenSet(accessToken: "a1", refreshToken: "r1", expiresAt: t0.addingTimeInterval(600))),
            now: { t0 }
        )

        #expect(try await session.accessToken() == "a1")
        #expect(await transport.requests.isEmpty)
    }

    @Test func concurrentCallersShareOneRefresh() async throws {
        // Refresh tokens are single use, so two overlapping refreshes would sign the user out.
        let transport = FakeTransport { request, index in
            #expect(request.url?.path == "/refresh")
            return json(#"{"access_token": "a\#(index + 2)", "token_type": "Bearer", "expires_in": 3600, "refresh_token": "r\#(index + 2)"}"#)
        }
        let store = MemoryTokenStore(
            TokenSet(accessToken: "a1", refreshToken: "r1", expiresAt: t0.addingTimeInterval(30),
                     userID: "user-1", username: "jane_lifts")
        )
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport, now: { t0 }),
            store: store, now: { t0 }
        )

        let results = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 { group.addTask { try await session.accessToken() } }
            return try await group.reduce(into: Set<String>()) { $0.insert($1) }
        }

        #expect(results == ["a2"])
        #expect(await transport.requests.count == 1)
        let saved = try #require(await store.tokens)
        #expect(saved.refreshToken == "r2")
        // Refresh responses omit identity; it carries over from sign-in.
        #expect(saved.userID == "user-1")
        #expect(saved.username == "jane_lifts")
    }

    @Test func aRejectedRefreshSignsTheUserOut() async throws {
        let transport = FakeTransport { _, _ in json(#"{"error": "invalid_grant"}"#, status: 400) }
        let store = MemoryTokenStore(TokenSet(accessToken: "a1", refreshToken: "dead", expiresAt: t0))
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport),
            store: store, now: { t0 }
        )

        await #expect(throws: OAuthError.reauthenticationRequired) { try await session.accessToken() }
        #expect(await store.tokens == nil)
        #expect(await session.isSignedIn() == false)
    }

    @Test func aBrokerOutageKeepsTheUserSignedIn() async throws {
        let transport = FakeTransport { _, _ in json("", status: 503) }
        let store = MemoryTokenStore(TokenSet(accessToken: "a1", refreshToken: "r1", expiresAt: t0))
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport),
            store: store, now: { t0 }
        )

        await #expect(throws: OAuthError.broker(status: 503)) { try await session.accessToken() }
        #expect(await store.tokens?.refreshToken == "r1")
    }

    @Test func aRotatedTokenIsNotRefreshedAgain() async throws {
        let transport = FakeTransport { _, _ in json("", status: 500) }
        let t0 = t0
        let session = AuthSession(
            broker: TokenBroker(baseURL: URL(string: "https://broker.example")!, transport: transport),
            store: MemoryTokenStore(TokenSet(accessToken: "a2", refreshToken: "r2", expiresAt: t0.addingTimeInterval(3600))),
            now: { t0 }
        )

        // The API rejected the old "a1", but the session already holds "a2".
        #expect(try await session.refreshedAccessToken(replacing: "a1") == "a2")
        #expect(await transport.requests.isEmpty)
    }
}
