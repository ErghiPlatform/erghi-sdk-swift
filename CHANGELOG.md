## 2.1.0 (2026-12-11)

Reads the platform's error envelope. Mostly additive; the one behaviour change is the `AFError` reason on a failed resource call (see the first Change below).

- New: `ErghiAPIError` (status, `code`, `message`, field `errors`, `retryAfter`, `extras`) carries every HTTP failure of a resource call. It arrives inside Alamofire's `AFError`; read it with `error.erghiAPIError`. Read the envelope `{ error, message, code, errors?, ...extras }`, the older shapes (`{ error: "<code>", message }`, ProblemDetails, GoTrue, upper-case billing codes), an empty or non-JSON body (status default code), and the OAuth token shape (`error` is the OAuth code, `error_description` the message).
- New: `ErghiErrorCodes`, generated from the platform's `ApiErrorCodes.cs` (`scripts/generate-error-codes.mjs` in erghi-sdks).
- Change: resource calls use a custom status validator, so a failed call is `AFError.responseValidationFailed(.customValidationFailed)` rather than `.unacceptableStatusCode`. Code matching the old reason must switch to `error.erghiAPIError?.statusCode`.
- Change: `auth.*` failures keep their `ErghiError` cases, now with the envelope's sentence (and a message for an empty 401/403/404 body).

## 2.0.0 (2026-12-08)

Breaking: the `Conversation` and `Message` models now match what the platform actually sends. Before this release neither could be decoded from a live response, so `createConversation`, `getConversation`, `getMessages`, `sendMessage` and `listConversations` always threw a `DecodingError`; callers have nothing working to preserve, but code that names the old fields must change.

- Fix: visitor calls send `X-Visitor-Token`. `createConversation` stores the `visitorToken` from the response and `getConversation`, `getMessages` and `sendMessage` send it for that conversation (the platform answers 401 without it). New `chat.setVisitorToken(_:for:)`, `chat.visitorToken(for:)` and `chat.clearVisitorToken(for:)` to restore a conversation after a restart. The token is a bearer credential and is never logged.
- Fix: `ConversationStatus` decodes the server's `Open`, `Assigned`, `Resolved`, `Closed`, `Queued` and `Snoozed` case-insensitively, and keeps any value it does not know as `.unknown(String)` instead of failing the response. It is now an enum with an associated value, so it is no longer `RawRepresentable<String>`; use `.rawValue` (lowercase) or switch over it. `MessageSender` and `MessageType` get the same tolerant decoding.
- Fix: `Message.senderId` is optional (null for visitors, the AI and API-key replies). `Message.sender` replaces `senderType` (`.visitor`, `.agent`, `.ai`, `.system`, `.unknown`), `readAt` replaces `isRead` (kept as a computed property), and `attachments`, `isAI`, `aiModel`, `source`, `replyToMessageId`, `replyOrigin` and `replyEngineName` are decoded.
- Fix: `Conversation` uses the server's names: `startedAt` and `closedAt` (not `createdAt`/`updatedAt`), `assignedAgentId` (not `assignedTo`), plus `workspaceId`, `channel`, `queuedAt`, `escalatedAt`, `queuePosition`, `messageCount`, `lastMessage`, `isRead` and `visitorToken`. `unreadCount` does not exist on the wire and is removed.
- Fix: chat responses decode dates with the SDK's tolerant decoder, so the server's seven-digit fractional seconds no longer fail.
- Fix: `listConversations`, `getConversation`, `getMessages`, `sendMessage` and `closeConversation` use `/api/v1/agent/conversations` when the client has `clientId` and `clientSecret` (scopes `chat:read` / `chat:write`); `listConversations` answered 403 for an API key before. Teammate access tokens and visitors keep `/api/conversations`. `markAsRead` stays teammate-only.
- Change: `SendMessageRequest` drops `metadata` (the server has no such field) and gains `replyToMessageId`.
- Fix: client credentials always use the agent endpoints; a stored visitor token is ignored for such a client (the platform would otherwise answer 401).
- Known limit: conversations read through the agent endpoints (client credentials) come back with `messageCount` 0, `lastMessage` nil, `isRead` true and `queuePosition` nil, because the platform's agent endpoints do not fill them in yet. They are only populated on the teammate and visitor surfaces until that is fixed server-side.
- Change: realtime `MessageReceived` events used to be dropped silently because they never decoded; they are now delivered on `messagePublisher`.
- Change: `Conversation.description` / `debugDescription` redact `visitorToken`; `auth.logout()` clears stored visitor tokens (closing a conversation keeps them). `ErghiConfig.apiKey` is deprecated: the platform does not accept it for chat.
- Tests: decoding and request-shape tests use responses captured from a local platform stack.

## 1.2.0 (2026-11-17)

- New: `ErghiClient.inbox` (labels, conversation labels, notes, saved replies, `unassignConversation`) and `ErghiClient.contacts` (list, search, get, update, block, unblock, erase, contact notes, notifications, mentionable members) with typed models. Labels, conversation notes and saved replies work against the current platform and need `view_conversations` (writes to labels and saved replies need `manage_inbox_settings`); Workspace API keys cannot hold `view_conversations`, `manage_inbox_settings` or `manage_contacts` (not in the platform's grantable key scopes), so these calls need a signed-in teammate's access token; with an API key they answer 403. Contacts, contact notes, notifications, `@mention` ids on notes and `unassign` need the platform release from ErghiPlatform/Erghi PR #256, live on api.erghi.ai since 2026-11-16; a self-hosted platform older than that answers 404. Erasing a contact is permanent. No workspace id is ever passed; it comes from the credential.

- New: `ErghiClient.insights` for Conversation Insights: `summary`, `listConversations` and `exportCSV`, with `InsightFilter`, `InsightSummary` and `InsightPage`. Needs the `view_insights` workspace permission, so use a signed-in Owner or Admin access token; API keys and client-credentials tokens get 403. On Starter, topics, categories and languages come back `nil` and the summary's `locked` field names them.

## 1.1.0 (2026-11-05)

- Fix: `AuthResource` now talks to the platform's real auth endpoints (`refresh` and `me`
  called paths that do not exist) and maps the auth server's snake_case session, which `login`
  could not decode before.
- New: `verifyEmail`, `forgotPassword`, `resetPassword`, `ChatResource.listConversations` and
  `closeConversation`.
- Fix: `markAsRead` used PUT; the endpoint is POST.
- Fix: the request interceptor no longer overwrites an `Authorization` header already on the
  request.
