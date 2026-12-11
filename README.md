# Erghi Swift SDK

Official Swift SDK for the [Erghi Platform](https://erghi.ai) — build AI-powered chat experiences in your iOS, macOS, tvOS, and watchOS apps.

[![Swift](https://img.shields.io/badge/Swift-5.9-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/Platform-iOS%20%7C%20macOS%20%7C%20tvOS%20%7C%20watchOS-blue.svg)](https://developer.apple.com)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen.svg)](https://swift.org/package-manager)

**🟢 Active tier.** See [`parity.json`](./parity.json) in this repo for exactly which platform
capabilities this SDK covers today, with file:line evidence, plus the cross-SDK
[PARITY.md](https://github.com/ErghiPlatform/erghi-sdks/blob/main/PARITY.md) in the main SDK repo
for how this compares to javascript/python/dotnet/flutter/react/angular/widget.

## Features

- ✅ 100% Swift with async/await support
- 🔐 JWT authentication with auto-refresh
- 💬 Real-time messaging with WebSocket (Starscream)
- 📱 iOS 15+, macOS 12+, tvOS 15+, watchOS 8+
- 🎯 Type-safe with Codable models
- 🔄 Combine framework integration
- 📦 Swift Package Manager support
- 🧪 Fully tested

## Installation

### Swift Package Manager

```swift
dependencies: [
    .package(url: "https://github.com/ErghiPlatform/erghi-sdk-swift.git", from: "2.1.0")
]
```

Or in Xcode:
1. File > Add Package Dependencies
2. Enter: `https://github.com/ErghiPlatform/erghi-sdk-swift.git`

## Quick Start

Set `apiURL` to `https://api.erghi.ai`. The WebSocket address is derived from it
(`wss://api.erghi.ai`) unless you pass `wsURL`.

### As your workspace, with an API key

For server-side code, scripts, and internal tools on a machine you control. Create a key in the
Erghi dashboard under **Deploy → Agent API keys** with only the scopes it needs, and pass its client
ID and secret. The client exchanges them for an access token at `POST /api/v1/auth/token` on the
first request and reuses it. API keys are on the Growth and Enterprise plans.

```swift
import ErghiSDK

let client = ErghiClient(
    config: ErghiConfig(
        apiURL: URL(string: "https://api.erghi.ai")!,
        clientId: ProcessInfo.processInfo.environment["ERGHI_CLIENT_ID"],
        clientSecret: ProcessInfo.processInfo.environment["ERGHI_CLIENT_SECRET"]
    )
)

let summary = try await client.insights.summary()
let labels = try await client.inbox.listLabels()
```

### As a teammate

For an app your team uses. Sign in with the teammate's Erghi email and password, or pass an access
token you already have. The token carries that person's role and permissions.

```swift
let client = ErghiClient(
    config: ErghiConfig(apiURL: URL(string: "https://api.erghi.ai")!)
)

try await client.auth.login(
    LoginRequest(email: "teammate@example.com", password: "...")
)

// or, with a token you already have:
client.auth.setTokens(accessToken: accessToken, refreshToken: nil)
```

Never put a client secret or a teammate's password in an app that you ship to customers.

The `apiKey` option is not used for authentication: it is sent as an `X-API-Key` header that the
platform ignores, and if set it replaces your access token on the WebSocket. Use a client ID and
secret, or an access token. It is deprecated.

Chat: a visitor needs no credentials (the SDK handles the visitor token); operators need client
credentials (`clientId` + `clientSecret`) with `chat:read` / `chat:write`. The legacy `apiKey` is
not accepted for chat. When a client has client credentials they take precedence over teammate
tokens and visitor tokens for every conversation call, so use a separate client for visitor chat.
`auth.logout()` forgets stored visitor tokens; closing a conversation keeps its token so the
visitor can still read it.

### Authentication

```swift
// Register
let auth = try await client.auth.register(
    RegisterRequest(
        email: "user@example.com",
        password: "SecurePass123!",
        firstName: "John",
        lastName: "Doe"
    )
)

// Login
let auth = try await client.auth.login(
    LoginRequest(
        email: "user@example.com",
        password: "SecurePass123!"
    )
)

// Get current user
let user = try await client.auth.me()

// Logout
try await client.auth.logout()
```

### Chat Operations

```swift
// Visitor (no credentials): create a conversation. The SDK keeps the per-conversation
// visitor token from the response and sends it as X-Visitor-Token on later calls for it.
let conversation = try await client.chat.createConversation(
    widgetId: "your-widget-id",
    metadata: ["page": AnyCodable("/products")]
)
print(conversation.status)   // .open; unknown future statuses decode as .unknown("...")

// Send a message and read the history
let message = try await client.chat.sendMessage(
    conversationId: conversation.id,
    request: SendMessageRequest(content: "Hello!")
)
let messages = try await client.chat.getMessages(
    conversationId: conversation.id,
    page: 1,
    limit: 50
)
// message.sender is .visitor / .agent / .ai; message.senderId is nil unless a teammate wrote it.

// Restore a conversation after an app restart (keep the token in the Keychain, never log it)
client.chat.setVisitorToken(savedToken, for: conversation.id)

// Operator (server-side, client credentials with chat:read / chat:write): list, reply, close.
// These go to /api/v1/agent/conversations, the surface open to workspace API keys.
//   let ops = ErghiClient(config: ErghiConfig(apiURL: url, clientId: id, clientSecret: secret))
//   let page = try await ops.chat.listConversations(limit: 20)
//   try await ops.chat.closeConversation(conversation.id)
// With a signed-in teammate's access token the same calls use /api/conversations.

// Mark as read (teammate access token; API keys get 403)
try await client.chat.markAsRead(conversationId: conversation.id)
```

### Real-Time with WebSocket & Combine

```swift
import Combine

class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    private let client: ErghiClient
    private var cancellables = Set<AnyCancellable>()
    
    init(client: ErghiClient) {
        self.client = client
        setupWebSocket()
    }
    
    private func setupWebSocket() {
        // Connect WebSocket
        client.connectWebSocket()
        
        // Subscribe to messages
        client.messagePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] message in
                self?.messages.append(message)
            }
            .store(in: &cancellables)
        
        // Join conversation
        client.joinConversation("conversation-id")
    }
    
    func sendMessage(_ text: String) async {
        client.sendTyping(conversationId: "conversation-id")
        
        let message = try? await client.chat.sendMessage(
            conversationId: "conversation-id",
            request: SendMessageRequest(content: text)
        )
    }
}
```

## SwiftUI Example

```swift
import SwiftUI
import ErghiSDK

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @State private var messageText = ""
    
    init(client: ErghiClient) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(client: client))
    }
    
    var body: some View {
        VStack {
            ScrollView {
                LazyVStack {
                    ForEach(viewModel.messages) { message in
                        MessageRow(message: message)
                    }
                }
            }
            
            HStack {
                TextField("Type a message", text: $messageText)
                    .textFieldStyle(.roundedBorder)
                
                Button("Send") {
                    Task {
                        await viewModel.sendMessage(messageText)
                        messageText = ""
                    }
                }
                .disabled(messageText.isEmpty)
            }
            .padding()
        }
        .navigationTitle("Chat")
    }
}

struct MessageRow: View {
    let message: Message
    
    var body: some View {
        HStack {
            if message.sender == .visitor {
                Spacer()
            }
            
            VStack(alignment: .leading) {
                Text(message.content)
                    .padding()
                    .background(message.sender == .visitor ? Color.blue : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(16)
                
                Text(message.createdAt, style: .time)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            if message.sender != .visitor {
                Spacer()
            }
        }
        .padding(.horizontal)
    }
}
```

## Inbox and Contacts

Workspace operations: use a signed-in teammate's access token on your server (workspace API keys cannot hold these permissions), never in a visitor's browser. The workspace comes from the credential. Contacts, notifications and `unassign` need platform PR #256; see the Inbox and contacts guide (`docs/docs/guides/INBOX_AND_CONTACTS.md` in erghi-sdks).

```swift
let labels = try await client.inbox.listLabels()
let vip = try await client.inbox.createLabel(name: "VIP", color: "#d97706")
_ = try await client.inbox.addConversationLabel(conversationId: conversationId, labelId: vip.id)
_ = try await client.inbox.createCannedResponse(shortCode: "hi", content: "Hello! How can I help?")

let page = try await client.contacts.list(search: "ann", pageSize: 20) // requires #256
try await client.contacts.block(id: page.items[0].id)
```

## Error Handling

```swift
do {
    try await client.auth.login(
        LoginRequest(email: "user@example.com", password: "wrong")
    )
} catch ErghiError.authenticationFailed(let message) {
    print("Auth error: \(message)")
} catch ErghiError.networkError(let message) {
    print("Network error: \(message)")
} catch {
    print("Error: \(error)")
}
```

## API Documentation

### ErghiClient

- `auth` - Authentication operations
- `chat` - Chat operations
- `connectWebSocket()` - Connect to real-time updates
- `disconnectWebSocket()` - Disconnect WebSocket
- `messagePublisher` - Combine publisher for real-time messages
- `sendTyping()` - Send typing indicator
- `joinConversation()` - Join conversation room
- `leaveConversation()` - Leave conversation room

### Models

- `User` - User model
- `AuthResponse` - Authentication response
- `Conversation` - Conversation model
- `Message` - Message model
- `PaginatedResponse<T>` - Paginated data

### Errors

- `ErghiError.authenticationFailed` - Auth errors
- `ErghiError.networkError` - Network errors
- `ErghiError.validationError` - Validation errors
- `ErghiError.notFound` - Resource not found
- `ErghiError.webSocketError` - WebSocket errors

## Development

This SDK is developed directly in this repository (previously mirrored out of the
`erghi-sdks` monorepo via `git subtree` — that step is gone now; this is the source
of truth).

```bash
# Build
swift build

# Run tests
swift test

# Generate documentation
swift package generate-documentation
```

## Requirements

- iOS 15.0+ / macOS 12.0+ / tvOS 15.0+ / watchOS 8.0+
- Swift 5.9+
- Xcode 15.0+

## Contributing

Contributions are welcome — open an issue or a pull request.

## License

MIT License - see [LICENSE](LICENSE) file

## Support

- 📧 Email: support@erghi.ai
- 💬 Discord: [Join our community](https://discord.gg/erghi)
- 📝 Issues: [GitHub Issues](https://github.com/ErghiPlatform/erghi-sdk-swift/issues)

---

Made with ❤️ by the Erghi team
