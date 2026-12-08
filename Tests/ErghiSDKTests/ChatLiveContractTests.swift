import XCTest
import Alamofire
@testable import ErghiSDK

/// Decoding and request-shape tests built on real platform responses (LiveFixtures).
final class ChatLiveContractTests: XCTestCase {
    typealias Stub = AuthContractTests.Stub

    func json(_ text: String) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any]
    }

    func makeChat(
        clientId: String? = nil, clientSecret: String? = nil,
        _ respond: @escaping (URLRequest) -> (Int, [String: Any])
    ) -> ChatResource {
        Stub.seen = []
        Stub.respond = respond
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Stub.self]
        let config = ErghiConfig(apiURL: URL(string: "https://erghi.test")!, clientId: clientId, clientSecret: clientSecret)
        let session = Session(configuration: configuration)
        return ChatResource(config: config, session: session, auth: AuthResource(config: config, session: session))
    }

    func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
        try WorkspaceHTTP.decoder.decode(T.self, from: Data(text.utf8))
    }

    // SDK-02: the server writes "Open"; seven-digit .NET ticks in dates.
    func testLiveCreateResponseDecodes() throws {
        let c = try decode(Conversation.self, LiveFixtures.createConversation)
        XCTAssertEqual(c.status, .open)
        XCTAssertEqual(c.channel, "web_widget")
        XCTAssertEqual(c.visitorToken, "VISITOR-TOKEN-REDACTED")
        XCTAssertNil(c.assignedAgentId)
        XCTAssertNil(c.closedAt)
        XCTAssertEqual(c.messageCount, 0)
    }

    func testLiveGetAndClosedConversationDecode() throws {
        let got = try decode(Conversation.self, LiveFixtures.getConversation)
        XCTAssertEqual(got.lastMessage?.content, "agent reply")
        XCTAssertEqual(got.messageCount, 2)
        let closed = try decode(Conversation.self, LiveFixtures.closedConversation)
        XCTAssertEqual(closed.status, .closed)
        XCTAssertNotNil(closed.closedAt)
    }

    func testLiveConversationListDecodes() throws {
        let page = try decode(PaginatedResponse<Conversation>.self, LiveFixtures.agentConversationList)
        XCTAssertEqual(page.data.count, 2)
        XCTAssertEqual(page.total, 10)
        XCTAssertEqual(page.totalPages, 5)
    }

    // SDK-03: senderId is null for visitor and agent-by-key messages.
    func testLiveMessagesDecodeWithNullSenderId() throws {
        let page = try decode(PaginatedResponse<Message>.self, LiveFixtures.visitorMessages)
        let m = try XCTUnwrap(page.data.first)
        XCTAssertNil(m.senderId)
        XCTAssertEqual(m.sender, .visitor)
        XCTAssertEqual(m.type, .text)
        XCTAssertFalse(m.isRead)
        let agent = try decode(Message.self, LiveFixtures.agentMessage)
        XCTAssertEqual(agent.sender, .agent)
        XCTAssertNil(agent.senderId)
    }

    func testStatusIsCaseTolerantAndNeverThrowsOnNewValues() throws {
        func status(_ s: String) throws -> ConversationStatus {
            try JSONDecoder().decode([ConversationStatus].self, from: Data("[\"\(s)\"]".utf8))[0]
        }
        XCTAssertEqual(try status("Queued"), .queued)
        XCTAssertEqual(try status("SNOOZED"), .snoozed)
        XCTAssertEqual(try status("assigned"), .assigned)
        XCTAssertEqual(try status("Resolved"), .resolved)
        XCTAssertEqual(try status("Escalated"), .unknown("Escalated"))
        XCTAssertEqual(ConversationStatus.queued.rawValue, "queued")
    }

    func testUnknownSenderAndTypeFallBack() throws {
        let text = LiveFixtures.agentMessage
            .replacingOccurrences(of: "\"sender\":\"agent\"", with: "\"sender\":\"robot\"")
            .replacingOccurrences(of: "\"type\":\"Text\"", with: "\"type\":\"Carousel\"")
        let m = try decode(Message.self, text)
        XCTAssertEqual(m.sender, .unknown("robot"))
        XCTAssertEqual(m.type, .unknown("Carousel"))
    }

    // SDK-01: the token from createConversation is sent on every later visitor call.
    func testVisitorTokenIsStoredAndSent() async throws {
        let chat = makeChat { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "POST" && path == "/api/conversations" { return (200, self.json(LiveFixtures.createConversation)) }
            if path.hasSuffix("/messages") && request.httpMethod == "POST" { return (200, self.json(LiveFixtures.agentMessage)) }
            if path.hasSuffix("/messages") { return (200, self.json(LiveFixtures.visitorMessages)) }
            return (200, self.json(LiveFixtures.getConversation))
        }
        let created = try await chat.createConversation(widgetId: "w-1")
        XCTAssertEqual(Stub.seen[0].request.value(forHTTPHeaderField: "X-Visitor-Token"), nil)
        XCTAssertEqual(chat.visitorToken(for: created.id), "VISITOR-TOKEN-REDACTED")

        _ = try await chat.sendMessage(conversationId: created.id, request: SendMessageRequest(content: "hi"))
        _ = try await chat.getMessages(conversationId: created.id)
        _ = try await chat.getConversation(created.id)
        for seen in Stub.seen.dropFirst() {
            XCTAssertEqual(seen.request.value(forHTTPHeaderField: "X-Visitor-Token"), "VISITOR-TOKEN-REDACTED")
            XCTAssertTrue(seen.request.url!.path.hasPrefix("/api/conversations/"))
        }
        // The token of one conversation is never sent for another.
        _ = try await chat.getConversation("other")
        XCTAssertNil(Stub.seen.last?.request.value(forHTTPHeaderField: "X-Visitor-Token"))

        chat.clearVisitorToken(for: created.id)
        XCTAssertNil(chat.visitorToken(for: created.id))
    }

    // SDK-05: client credentials use the API-key conversation surface.
    func testClientCredentialsUseAgentEndpoints() async throws {
        let chat = makeChat(clientId: "cid", clientSecret: "secret") { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/auth/token" { return (200, ["access_token": "m2m", "token_type": "Bearer", "expires_in": 3600]) }
            if path.hasSuffix("/messages") && request.httpMethod == "POST" { return (200, self.json(LiveFixtures.agentMessage)) }
            if path.hasSuffix("/close") { return (200, self.json(LiveFixtures.closedConversation)) }
            return (200, self.json(LiveFixtures.agentConversationList))
        }
        _ = try await chat.listConversations(limit: 2)
        let sent = try await chat.sendMessage(conversationId: "c-1", request: SendMessageRequest(content: "reply"))
        try await chat.closeConversation("c-1")
        XCTAssertEqual(sent.sender, .agent)
        let paths = Stub.seen.map { $0.request.url?.path ?? "" }.filter { $0 != "/api/v1/auth/token" }
        XCTAssertEqual(paths, [
            "/api/v1/agent/conversations",
            "/api/v1/agent/conversations/c-1/messages",
            "/api/v1/agent/conversations/c-1/close",
        ])
    }

    func testSendBodyUsesLowercaseTypeAndOptionalReplyTo() async throws {
        let chat = makeChat { _ in (200, self.json(LiveFixtures.agentMessage)) }
        _ = try await chat.sendMessage(conversationId: "c-1", request: SendMessageRequest(content: "hi", replyToMessageId: "m-0"))
        let body = try XCTUnwrap(Stub.seen.last?.body)
        XCTAssertEqual(body["type"] as? String, "text")
        XCTAssertEqual(body["replyToMessageId"] as? String, "m-0")
        XCTAssertEqual(body["content"] as? String, "hi")
    }
}
