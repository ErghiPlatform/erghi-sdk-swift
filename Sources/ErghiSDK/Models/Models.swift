import Foundation

// MARK: - User

public struct User: Codable, Equatable, Identifiable {
    public let id: String
    public let email: String
    public let firstName: String
    public let lastName: String
    public let phoneNumber: String?
    public let avatarUrl: String?
    public let role: UserRole
    public let emailVerified: Bool
    public let createdAt: Date
    public let updatedAt: Date
    
    public var fullName: String {
        "\(firstName) \(lastName)"
    }
}

public enum UserRole: String, Codable {
    case admin
    case member
    case viewer
}

// MARK: - Auth

public struct AuthResponse: Codable {
    public let accessToken: String
    public let refreshToken: String
    public let user: User
    public let expiresIn: Int
}

public struct RegisterRequest: Codable {
    public let email: String
    public let password: String
    public let firstName: String
    public let lastName: String
    public let phoneNumber: String?
    
    public init(
        email: String,
        password: String,
        firstName: String,
        lastName: String,
        phoneNumber: String? = nil
    ) {
        self.email = email
        self.password = password
        self.firstName = firstName
        self.lastName = lastName
        self.phoneNumber = phoneNumber
    }
}

public struct LoginRequest: Codable {
    public let email: String
    public let password: String
    
    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }
}

public struct RefreshRequest: Codable {
    public let refreshToken: String
    
    public init(refreshToken: String) {
        self.refreshToken = refreshToken
    }
}

// MARK: - Conversation

/// A conversation as the platform returns it.
///
/// `messageCount`, `lastMessage`, `isRead` and `queuePosition` are only populated on the
/// teammate and visitor surfaces. Conversations read with client credentials (the agent
/// endpoints) currently come back with `messageCount == 0`, `lastMessage == nil`, `isRead == true`
/// and `queuePosition == nil` until the platform fix ships; use `getMessages` for those.
///
/// `description` and `debugDescription` redact `visitorToken`. `startedAt` / `closedAt` are the server's names for
/// created / closed; there is no `updatedAt` or unread counter on the wire.
public struct Conversation: Codable, Equatable, Identifiable, CustomStringConvertible, CustomDebugStringConvertible {
    public let id: String
    public let workspaceId: String?
    public let widgetId: String
    public let visitorId: String?
    public let assignedAgentId: String?
    public let status: ConversationStatus
    /// e.g. `web_widget`, `whatsapp`; open-ended, so a string.
    public let channel: String?
    public let startedAt: Date
    public let closedAt: Date?
    public let metadata: [String: AnyCodable]?
    public let queuedAt: Date?
    public let escalatedAt: Date?
    public let queuePosition: Int?
    public let messageCount: Int
    public let lastMessage: LastMessage?
    public let isRead: Bool
    /// Present only on the response to `createConversation`. `ChatResource` stores it and sends it
    /// as `X-Visitor-Token` on that conversation's later calls; you normally never need it. It is a
    /// bearer credential: do not log it.
    public let visitorToken: String?

    public struct LastMessage: Codable, Equatable {
        public let content: String
        public let timestamp: Date
    }

    public var description: String {
        "Conversation(id: \(id), status: \(status.rawValue), widgetId: \(widgetId), visitorToken: \(visitorToken == nil ? "nil" : "<redacted>"))"
    }

    public var debugDescription: String { description }

    private enum CodingKeys: String, CodingKey {
        case id, workspaceId, widgetId, visitorId, assignedAgentId, status, channel, startedAt, closedAt
        case metadata, queuedAt, escalatedAt, queuePosition, messageCount, lastMessage, isRead, visitorToken
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        workspaceId = try c.decodeIfPresent(String.self, forKey: .workspaceId)
        widgetId = try c.decode(String.self, forKey: .widgetId)
        visitorId = try c.decodeIfPresent(String.self, forKey: .visitorId)
        assignedAgentId = try c.decodeIfPresent(String.self, forKey: .assignedAgentId)
        status = try c.decode(ConversationStatus.self, forKey: .status)
        channel = try c.decodeIfPresent(String.self, forKey: .channel)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        closedAt = try c.decodeIfPresent(Date.self, forKey: .closedAt)
        metadata = try c.decodeIfPresent([String: AnyCodable].self, forKey: .metadata)
        queuedAt = try c.decodeIfPresent(Date.self, forKey: .queuedAt)
        escalatedAt = try c.decodeIfPresent(Date.self, forKey: .escalatedAt)
        queuePosition = try c.decodeIfPresent(Int.self, forKey: .queuePosition)
        messageCount = try c.decodeIfPresent(Int.self, forKey: .messageCount) ?? 0
        lastMessage = try c.decodeIfPresent(LastMessage.self, forKey: .lastMessage)
        isRead = try c.decodeIfPresent(Bool.self, forKey: .isRead) ?? true
        visitorToken = try c.decodeIfPresent(String.self, forKey: .visitorToken)
    }
}

/// Conversation lifecycle state. The server writes the C# enum name (`Open`, `Queued`, ...); this
/// type reads it case-insensitively and keeps any value it does not know in `.unknown` rather
/// than failing the whole response, so a new server status never breaks decoding.
public enum ConversationStatus: Equatable, Hashable, Codable, Sendable {
    case open
    case assigned
    case resolved
    case closed
    /// Waiting for a human agent (the inbox's Pending tab).
    case queued
    /// Hidden from the active inbox until it is un-snoozed.
    case snoozed
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue.lowercased() {
        case "open": self = .open
        case "assigned": self = .assigned
        case "resolved": self = .resolved
        case "closed": self = .closed
        case "queued": self = .queued
        case "snoozed": self = .snoozed
        default: self = .unknown(rawValue)
        }
    }

    /// Lowercase wire-style name, e.g. for the `status` filter of `listConversations`.
    public var rawValue: String {
        switch self {
        case .open: return "open"
        case .assigned: return "assigned"
        case .resolved: return "resolved"
        case .closed: return "closed"
        case .queued: return "queued"
        case .snoozed: return "snoozed"
        case .unknown(let value): return value
        }
    }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - Message

public struct Message: Codable, Equatable, Identifiable {
    public let id: String
    public let conversationId: String
    /// Who wrote it: visitor, agent, ai, ...
    public let sender: MessageSender
    /// The teammate's id for a human agent's message. `nil` for visitors, AI and API-key replies.
    public let senderId: String?
    public let type: MessageType
    public let content: String
    public let attachments: [MessageAttachment]?
    public let createdAt: Date
    /// When the message was read; `nil` while unread.
    public let readAt: Date?
    public let isAI: Bool
    public let aiModel: String?
    /// e.g. `voice` for a transcribed voice note.
    public let source: String?
    public let replyToMessageId: String?
    /// `ErghiAi`, `ExternalAgent` or `CustomModel` on bot replies, otherwise `nil`.
    public let replyOrigin: String?
    public let replyEngineName: String?

    public var isRead: Bool { readAt != nil }

    private enum CodingKeys: String, CodingKey {
        case id, conversationId, sender, senderId, type, content, attachments, createdAt, readAt
        case isAI, aiModel, source, replyToMessageId, replyOrigin, replyEngineName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        conversationId = try c.decode(String.self, forKey: .conversationId)
        sender = try c.decode(MessageSender.self, forKey: .sender)
        senderId = try c.decodeIfPresent(String.self, forKey: .senderId)
        type = try c.decodeIfPresent(MessageType.self, forKey: .type) ?? .text
        content = try c.decode(String.self, forKey: .content)
        attachments = try c.decodeIfPresent([MessageAttachment].self, forKey: .attachments)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        readAt = try c.decodeIfPresent(Date.self, forKey: .readAt)
        isAI = try c.decodeIfPresent(Bool.self, forKey: .isAI) ?? false
        aiModel = try c.decodeIfPresent(String.self, forKey: .aiModel)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        replyToMessageId = try c.decodeIfPresent(String.self, forKey: .replyToMessageId)
        replyOrigin = try c.decodeIfPresent(String.self, forKey: .replyOrigin)
        replyEngineName = try c.decodeIfPresent(String.self, forKey: .replyEngineName)
    }
}

public struct MessageAttachment: Codable, Equatable, Identifiable {
    public let id: String
    public let filename: String
    public let contentType: String
    public let size: Int64
    /// A presigned download URL valid for up to 7 days.
    public let url: String?
    /// `Pending`, `Clean`, `Infected` or `Error`.
    public let scanStatus: String?
}

/// Who wrote a message. Case-insensitive; unknown senders are kept in `.unknown`.
public enum MessageSender: Equatable, Hashable, Codable, Sendable {
    case visitor
    case agent
    case ai
    case system
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue.lowercased() {
        case "visitor", "user": self = .visitor
        case "agent": self = .agent
        case "ai", "bot", "assistant": self = .ai
        case "system": self = .system
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .visitor: return "visitor"
        case .agent: return "agent"
        case .ai: return "ai"
        case .system: return "system"
        case .unknown(let value): return value
        }
    }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Message kind. The server writes `Text`, `Image`, `File`, `System`; case-insensitive on read.
public enum MessageType: Equatable, Hashable, Codable, Sendable {
    case text
    case image
    case file
    case system
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue.lowercased() {
        case "text": self = .text
        case "image": self = .image
        case "file": self = .file
        case "system": self = .system
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .text: return "text"
        case .image: return "image"
        case .file: return "file"
        case .system: return "system"
        case .unknown(let value): return value
        }
    }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct SendMessageRequest: Codable {
    public let content: String
    public let type: MessageType
    /// Quote an earlier message of the same conversation.
    public let replyToMessageId: String?

    public init(
        content: String,
        type: MessageType = .text,
        replyToMessageId: String? = nil
    ) {
        self.content = content
        self.type = type
        self.replyToMessageId = replyToMessageId
    }
}

// MARK: - Pagination

public struct PaginatedResponse<T: Codable>: Codable {
    public let data: [T]
    public let page: Int
    public let limit: Int
    public let total: Int
    public let totalPages: Int
}

// MARK: - AnyCodable Helper

public struct AnyCodable: Codable, Equatable {
    public let value: Any
    
    public init(_ value: Any) {
        self.value = value
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            value = dictionary.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dictionary as [String: Any]:
            try container.encode(dictionary.mapValues { AnyCodable($0) })
        default:
            try container.encodeNil()
        }
    }
    
    public static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        String(describing: lhs.value) == String(describing: rhs.value)
    }
}

// MARK: - TokenResponse

public struct TokenResponse: Codable, Sendable {
    public let accessToken: String
    public let tokenType: String
    public let expiresIn: Int
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
}

