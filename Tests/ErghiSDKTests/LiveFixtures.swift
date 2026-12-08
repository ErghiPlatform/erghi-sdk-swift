import Foundation

/// Responses captured from a local platform stack (gateway :5080, 2026-12-08) and kept
/// verbatim, except the visitor token, which is replaced by a placeholder.
enum LiveFixtures {
    static let createConversation = #"""
{"id":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","workspaceId":"315f3caa-f5bf-4acb-b5b1-5028d4a1cb0e","widgetId":"4246058e-80dd-4629-b6ef-8d93a4eaeafb","visitorId":"4ee8bc2b-8f3d-46d6-995b-27842bcc5417","assignedAgentId":null,"status":"Open","channel":"web_widget","startedAt":"2026-12-08T14:50:08.4938454Z","closedAt":null,"metadata":{"pageUrl":null,"referrer":null,"ipAddress":null,"inactivityWarningSentAt":null,"browserLanguage":null},"queuedAt":null,"escalatedAt":null,"queuePosition":null,"messageCount":0,"lastMessage":null,"isRead":true,"visitorToken":"VISITOR-TOKEN-REDACTED"}
"""#
    static let visitorMessages = #"""
{"data":[{"id":"cae6c63c-cac2-4e6f-b316-c9a066d22209","conversationId":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","sender":"visitor","senderId":null,"type":"Text","content":"hello from capture","attachments":null,"createdAt":"2026-12-08T14:50:08.874258Z","readAt":null,"isAI":false,"aiModel":null,"source":null,"actions":null,"replyToMessageId":null,"replyOrigin":null,"replyEngineName":null,"products":null}],"total":1,"page":1,"limit":50,"totalPages":1}
"""#
    static let agentMessage = #"""
{"id":"07b696f9-ce00-4507-a83d-be5ec599259b","conversationId":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","sender":"agent","senderId":null,"type":"Text","content":"agent reply","attachments":null,"createdAt":"2026-12-08T14:50:09.4310826Z","readAt":null,"isAI":false,"aiModel":null,"source":null,"actions":null,"replyToMessageId":null,"replyOrigin":null,"replyEngineName":null,"products":null}
"""#
    static let agentConversationList = #"""
{"data":[{"id":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","workspaceId":"315f3caa-f5bf-4acb-b5b1-5028d4a1cb0e","widgetId":"4246058e-80dd-4629-b6ef-8d93a4eaeafb","visitorId":"4ee8bc2b-8f3d-46d6-995b-27842bcc5417","assignedAgentId":null,"status":"Open","channel":"web_widget","startedAt":"2026-12-08T14:50:08.493845Z","closedAt":null,"metadata":{"pageUrl":null,"referrer":null,"ipAddress":null,"inactivityWarningSentAt":null,"browserLanguage":null},"queuedAt":null,"escalatedAt":null,"queuePosition":null,"messageCount":0,"lastMessage":null,"isRead":true,"visitorToken":null},{"id":"1fc3cfb9-73a2-40ef-926b-13be31e75119","workspaceId":"315f3caa-f5bf-4acb-b5b1-5028d4a1cb0e","widgetId":"4246058e-80dd-4629-b6ef-8d93a4eaeafb","visitorId":"ebe8af3a-72df-4c53-b91a-7de193ac5687","assignedAgentId":null,"status":"Open","channel":"web_widget","startedAt":"2026-12-08T14:46:05.479624Z","closedAt":null,"metadata":{"pageUrl":null,"referrer":null,"ipAddress":null,"inactivityWarningSentAt":null,"browserLanguage":null},"queuedAt":null,"escalatedAt":null,"queuePosition":null,"messageCount":0,"lastMessage":null,"isRead":true,"visitorToken":null}],"total":10,"page":1,"limit":2,"totalPages":5}
"""#
    static let getConversation = #"""
{"id":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","workspaceId":"315f3caa-f5bf-4acb-b5b1-5028d4a1cb0e","widgetId":"4246058e-80dd-4629-b6ef-8d93a4eaeafb","visitorId":"4ee8bc2b-8f3d-46d6-995b-27842bcc5417","assignedAgentId":null,"status":"Open","channel":"web_widget","startedAt":"2026-12-08T14:50:08.493845Z","closedAt":null,"metadata":{"pageUrl":null,"referrer":null,"ipAddress":null,"inactivityWarningSentAt":null,"browserLanguage":null},"queuedAt":null,"escalatedAt":null,"queuePosition":null,"messageCount":2,"lastMessage":{"content":"agent reply","timestamp":"2026-12-08T14:50:09.431082Z"},"isRead":true,"visitorToken":null}
"""#

    static let closedConversation = #"""
{"id":"a4f415c6-5131-4b3f-b3d3-5b5932ec3874","workspaceId":"315f3caa-f5bf-4acb-b5b1-5028d4a1cb0e","widgetId":"4246058e-80dd-4629-b6ef-8d93a4eaeafb","visitorId":"4ee8bc2b-8f3d-46d6-995b-27842bcc5417","assignedAgentId":null,"status":"Closed","channel":"web_widget","startedAt":"2026-12-08T14:50:08.493845Z","closedAt":"2026-12-08T14:50:09.9604717Z","metadata":{"pageUrl":null,"referrer":null,"ipAddress":null,"inactivityWarningSentAt":null,"browserLanguage":null},"queuedAt":null,"escalatedAt":null,"queuePosition":null,"messageCount":0,"lastMessage":null,"isRead":true,"visitorToken":null}
"""#
}
