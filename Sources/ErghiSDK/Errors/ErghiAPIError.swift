import Alamofire
import Foundation

/// An error response from the platform, read from its error envelope
/// `{ error: <sentence>, message: <same>, code: <snake_case>, errors?: {field: [msgs]}, ...camelCase extras }`.
///
/// It also reads the shapes production served before the envelope (`{ error: "<code>", message }`,
/// `{ error: "<sentence>" }`, ProblemDetails, GoTrue `msg` / `error_description`, an upper-case billing code) and
/// an empty or non-JSON body. The OAuth token endpoint keeps RFC 6749: `error` is the OAuth code and
/// `error_description` the message.
///
/// Resource calls surface it inside Alamofire's `AFError`; read it with `error.erghiAPIError`.
public struct ErghiAPIError: Error, LocalizedError, @unchecked Sendable {
    /// Code an error with no (or an unreadable) body gets, by HTTP status.
    public static let statusDefaultCodes: [Int: String] = [
        400: "bad_request", 401: "unauthorized", 402: "payment_required", 403: "forbidden",
        404: "not_found", 405: "method_not_allowed", 409: "conflict", 413: "payload_too_large",
        415: "unsupported_media_type", 422: "unprocessable_entity", 429: "rate_limited",
        500: "internal_error", 502: "bad_gateway", 503: "service_unavailable",
    ]

    /// HTTP status.
    public let statusCode: Int
    /// Machine code to branch on (see `ErghiErrorCodes`). Never empty.
    public let code: String
    /// Sentence safe to show to a user.
    public let message: String
    /// Per-field messages of a `validation_failed` response.
    public let errors: [String: [String]]?
    /// Seconds to wait, from `retryAfter` in the body or the `Retry-After` header.
    public let retryAfter: Int?
    /// Every other top-level field (`limit`, `maxBytes`, `humanName`, ...).
    public let extras: [String: Any]

    public var errorDescription: String? { message }

    public static func defaultCode(forStatus status: Int) -> String {
        statusDefaultCodes[status] ?? (status >= 500 ? "internal_error" : "bad_request")
    }

    /// Reads an error response of any known shape. Never fails.
    public init(statusCode: Int, data: Data?, headers: [AnyHashable: Any] = [:], fallbackMessage: String? = nil) {
        self.statusCode = statusCode
        var json: [String: Any]?
        if let data = data, !data.isEmpty {
            json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
        func str(_ value: Any?) -> String? {
            guard let s = value as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return s
        }
        let lower = try! NSRegularExpression(pattern: "^[a-z][a-z0-9_]*$")
        let upper = try! NSRegularExpression(pattern: "^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$")
        func matches(_ r: NSRegularExpression, _ s: String) -> Bool {
            r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
        }

        let bodyError = str(json?["error"])
        var resolved = str(json?["code"])
        if resolved == nil, let e = bodyError, matches(lower, e) || matches(upper, e) { resolved = e }
        resolved = resolved?.lowercased()
        if let r = resolved, matches(lower, r) { self.code = r } else { self.code = Self.defaultCode(forStatus: statusCode) }

        self.message = str(json?["error_description"]) ?? str(json?["message"]) ?? bodyError
            ?? str(json?["detail"]) ?? str(json?["title"]) ?? str(json?["msg"])
            ?? fallbackMessage ?? "HTTP \(statusCode)"

        var fieldErrors: [String: [String]] = [:]
        if let raw = json?["errors"] as? [String: Any] {
            for (field, value) in raw {
                if let list = value as? [Any] { fieldErrors[field] = list.compactMap { $0 as? String } }
                else if let one = value as? String { fieldErrors[field] = [one] }
            }
        }
        self.errors = fieldErrors.isEmpty ? nil : fieldErrors

        let known: Set<String> = ["error", "message", "code", "errors", "error_description", "retryAfter"]
        var extras: [String: Any] = [:]
        for (key, value) in json ?? [:] where !known.contains(key) {
            // Reply-engine errors used `human_name` before the envelope; they say `humanName` now.
            extras[key == "human_name" && json?["humanName"] == nil ? "humanName" : key] = value
        }
        self.extras = extras

        var retry: Int?
        if let n = json?["retryAfter"] as? NSNumber { retry = n.intValue }
        else {
            for (key, value) in headers where "\(key)".lowercased() == "retry-after" { retry = Int("\(value)") }
        }
        self.retryAfter = retry
    }
}

extension DataRequest {
    /// Like `validate()` for 2xx, but a failure carries an `ErghiAPIError` (read it with `error.erghiAPIError`).
    func validateErghi() -> Self {
        validate { _, response, data in
            if (200..<300).contains(response.statusCode) { return .success(()) }
            return .failure(ErghiAPIError(statusCode: response.statusCode, data: data, headers: response.allHeaderFields))
        }
    }
}

extension Error {
    /// The `ErghiAPIError` inside a failed resource call (it arrives wrapped in `AFError`), or nil.
    public var erghiAPIError: ErghiAPIError? {
        if let e = self as? ErghiAPIError { return e }
        return (self as? AFError)?.underlyingError as? ErghiAPIError
    }
}
