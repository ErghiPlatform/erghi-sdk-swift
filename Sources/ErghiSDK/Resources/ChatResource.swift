import Foundation
import Alamofire

/// Chat resource for Erghi SDK.
///
/// Two kinds of caller use it:
/// - A **visitor** (no credentials): `createConversation` returns a per-conversation visitor
///   token, which this resource keeps and sends as `X-Visitor-Token` on every later call for that
///   conversation. Without it the platform answers 401.
/// - An **operator** with client credentials (`clientId` + `clientSecret`, scopes `chat:read` /
///   `chat:write`): reads, replies and closes go to `/api/v1/agent/conversations`, the surface
///   open to workspace API keys. A signed-in teammate (access token) uses `/api/conversations`.
///
/// Client credentials take precedence over teammate tokens and visitor tokens for conversation
/// calls: a client built with `clientId` and `clientSecret` always uses the agent endpoints.
/// Chat needs those credentials (or a visitor token / teammate token); the legacy `apiKey` is not
/// accepted by the platform for chat.
///
/// The workspace always comes from the credential, never from a parameter.
public class ChatResource {
    private static let visitorTokenHeader = "X-Visitor-Token"
    private static let agentBase = "/api/v1/agent/conversations"
    private static let userBase = "/api/conversations"

    private let config: ErghiConfig
    private let session: Session
    private let auth: AuthResource
    private let getVisitorId: (() -> String?)?
    private let tokenLock = NSLock()
    private var visitorTokens: [String: String] = [:]

    init(config: ErghiConfig, session: Session, auth: AuthResource, getVisitorId: (() -> String?)? = nil) {
        self.config = config
        self.session = session
        self.auth = auth
        self.getVisitorId = getVisitorId
    }

    // MARK: - Visitor token

    /// Remember a visitor token for a conversation (for example one restored from your own
    /// storage after an app restart). `createConversation` does this for you.
    public func setVisitorToken(_ token: String, for conversationId: String) {
        tokenLock.lock(); defer { tokenLock.unlock() }
        visitorTokens[conversationId] = token
    }

    /// The visitor token held for a conversation, if any. It is a bearer credential: never log it.
    public func visitorToken(for conversationId: String) -> String? {
        tokenLock.lock(); defer { tokenLock.unlock() }
        return visitorTokens[conversationId]
    }

    public func clearVisitorToken(for conversationId: String) {
        tokenLock.lock(); defer { tokenLock.unlock() }
        visitorTokens[conversationId] = nil
    }

    /// Forget every stored visitor token. `auth.logout()` calls this; closing a conversation does
    /// not, so the visitor can still read it afterwards.
    public func clearAllVisitorTokens() {
        tokenLock.lock(); defer { tokenLock.unlock() }
        visitorTokens.removeAll()
    }

    // MARK: - Conversations

    /// Get conversation by ID
    public func getConversation(_ id: String) async throws -> Conversation {
        try await session.request(
            url("\(base(for: id))/\(WorkspaceHTTP.seg(id))"),
            method: .get,
            headers: headers(for: id)
        )
        .validateErghi()
        .serializingDecodable(Conversation.self, decoder: WorkspaceHTTP.decoder)
        .value
    }

    /// List the workspace's conversations, newest first.
    ///
    /// Needs an operator credential: client credentials with the `chat:read` scope (uses
    /// `/api/v1/agent/conversations`) or a signed-in teammate's access token. A visitor has no
    /// workspace-wide list and gets 401.
    public func listConversations(
        page: Int = 1,
        limit: Int = 50,
        status: String? = nil
    ) async throws -> PaginatedResponse<Conversation> {
        var parameters: [String: Any] = ["page": page, "limit": limit]
        if let status = status { parameters["status"] = status }
        return try await session.request(
            url(usesClientCredentials ? Self.agentBase : Self.userBase),
            method: .get,
            parameters: parameters,
            encoding: URLEncoding.queryString,
            headers: headers(for: nil)
        )
        .validateErghi()
        .serializingDecodable(PaginatedResponse<Conversation>.self, decoder: WorkspaceHTTP.decoder)
        .value
    }

    /// Close a conversation. Operator-only: needs client credentials with `chat:write` or a
    /// teammate's access token; a visitor token is not enough.
    public func closeConversation(_ id: String) async throws {
        _ = try await session.request(
            url("\(operatorBase)/\(WorkspaceHTTP.seg(id))/close"),
            method: .post,
            headers: headers(for: nil)
        )
        .validateErghi()
        .serializingData(emptyResponseCodes: [200, 204])
        .value
    }

    /// Create a new conversation. The visitor token in the response is stored and used for
    /// this conversation's later calls.
    public func createConversation(
        widgetId: String,
        metadata: [String: AnyCodable]? = nil
    ) async throws -> Conversation {
        var parameters: [String: Any] = [
            "widgetId": widgetId
        ]
        if let metadata = metadata {
            parameters["metadata"] = metadata
        }
        if let visitorId = getVisitorId?() {
            parameters["visitorId"] = visitorId
        }

        let conversation = try await session.request(
            url(Self.userBase),
            method: .post,
            parameters: parameters,
            encoding: JSONEncoding.default,
            headers: headers(for: nil)
        )
        .validateErghi()
        .serializingDecodable(Conversation.self, decoder: WorkspaceHTTP.decoder)
        .value
        if let token = conversation.visitorToken, !token.isEmpty {
            setVisitorToken(token, for: conversation.id)
        }
        return conversation
    }

    // MARK: - Messages

    /// Get messages for a conversation
    public func getMessages(
        conversationId: String,
        page: Int = 1,
        limit: Int = 50
    ) async throws -> PaginatedResponse<Message> {
        let parameters: [String: Any] = [
            "page": page,
            "limit": limit
        ]
        return try await session.request(
            url("\(base(for: conversationId))/\(WorkspaceHTTP.seg(conversationId))/messages"),
            method: .get,
            parameters: parameters,
            headers: headers(for: conversationId)
        )
        .validateErghi()
        .serializingDecodable(PaginatedResponse<Message>.self, decoder: WorkspaceHTTP.decoder)
        .value
    }

    /// Send a message. As a visitor it is the visitor's message; with client credentials
    /// (scope `chat:write`) it is an agent reply.
    public func sendMessage(
        conversationId: String,
        request: SendMessageRequest
    ) async throws -> Message {
        try await session.request(
            url("\(base(for: conversationId))/\(WorkspaceHTTP.seg(conversationId))/messages"),
            method: .post,
            parameters: request,
            encoder: JSONParameterEncoder.default,
            headers: headers(for: conversationId)
        )
        .validateErghi()
        .serializingDecodable(Message.self, decoder: WorkspaceHTTP.decoder)
        .value
    }

    /// Mark messages as read. Operator-only (teammate access token); API keys get 403.
    public func markAsRead(conversationId: String) async throws {
        _ = try await session.request(
            url("\(Self.userBase)/\(WorkspaceHTTP.seg(conversationId))/read"),
            method: .post,
            headers: headers(for: nil)
        )
        .validateErghi()
        .serializingData(emptyResponseCodes: [200, 204])
        .value
    }

    // MARK: - Private

    private var usesClientCredentials: Bool {
        config.clientId != nil && config.clientSecret != nil
    }

    /// Operator calls with client credentials use the API-key surface; everything else the
    /// signed-in/visitor surface.
    private var operatorBase: String {
        usesClientCredentials ? Self.agentBase : Self.userBase
    }

    /// Client credentials always select the API-key surface: the request then carries the M2M
    /// bearer, which the visitor surface would treat as a (non-user) teammate and refuse, so a
    /// stored visitor token is ignored. Without credentials the visitor/teammate surface is used.
    private func base(for conversationId: String) -> String {
        operatorBase
    }

    private func url(_ path: String) -> URL {
        URL(string: path, relativeTo: config.apiURL)!.absoluteURL
    }

    private func headers(for conversationId: String?) -> HTTPHeaders {
        var headers = HTTPHeaders()
        headers.add(.contentType("application/json"))

        if !usesClientCredentials, let conversationId = conversationId, let token = visitorToken(for: conversationId) {
            headers.add(name: Self.visitorTokenHeader, value: token)
        }
        if let apiKey = config.apiKey {
            headers.add(name: "X-API-Key", value: apiKey)
        } else if let accessToken = auth.accessToken {
            headers.add(.authorization(bearerToken: accessToken))
        }

        return headers
    }
}
