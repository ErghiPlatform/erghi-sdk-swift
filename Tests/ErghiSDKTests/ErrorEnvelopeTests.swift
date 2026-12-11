import XCTest
import Alamofire
@testable import ErghiSDK

final class ErrorEnvelopeTests: XCTestCase {
    private func err(_ status: Int, _ body: String?, headers: [AnyHashable: Any] = [:]) -> ErghiAPIError {
        ErghiAPIError(statusCode: status, data: body?.data(using: .utf8), headers: headers)
    }

    func testEnvelopeExposesCodeMessageStatusErrorsAndExtras() {
        let e = err(400, #"{"error":"Name is required.","message":"Name is required.","code":"validation_failed","errors":{"name":["Name is required."]},"limit":3}"#)
        XCTAssertEqual(e.code, ErghiErrorCodes.validationFailed)
        XCTAssertEqual(e.message, "Name is required.")
        XCTAssertEqual(e.statusCode, 400)
        XCTAssertEqual(e.errors?["name"], ["Name is required."])
        XCTAssertEqual(e.extras["limit"] as? Int, 3)
    }

    func testOldShapeWhereErrorIsTheCode() {
        let e = err(404, #"{"error":"site_not_found","message":"Site not found."}"#)
        XCTAssertEqual(e.code, "site_not_found")
        XCTAssertEqual(e.message, "Site not found.")
    }

    func testUpperCaseBillingCodeIsLowercased() {
        XCTAssertEqual(err(500, #"{"error":"UNKNOWN_PROVIDER"}"#).code, "unknown_provider")
    }

    func testProblemDetails() {
        let e = err(400, #"{"title":"One or more validation errors occurred.","errors":{"email":["Invalid"]}}"#)
        XCTAssertEqual(e.message, "One or more validation errors occurred.")
        XCTAssertEqual(e.errors?["email"], ["Invalid"])
        XCTAssertEqual(e.code, "bad_request")
    }

    func testEmptyAndNonJsonBodiesGetTheStatusDefault() {
        for (status, code) in ErghiAPIError.statusDefaultCodes {
            for body in [nil, "", "<html>x</html>"] as [String?] {
                let e = err(status, body)
                XCTAssertEqual(e.code, code)
                XCTAssertFalse(e.message.isEmpty)
            }
        }
    }

    func testRetryAfterFromBodyThenHeader() {
        XCTAssertEqual(err(429, #"{"error":"x","code":"rate_limited","retryAfter":17}"#).retryAfter, 17)
        XCTAssertEqual(err(429, #"{"error":"slow"}"#, headers: ["Retry-After": "9"]).retryAfter, 9)
    }

    func testOAuthTokenErrorShape() {
        let e = err(401, #"{"error":"invalid_client","error_description":"Invalid client credentials.","message":"Invalid client credentials.","code":"invalid_client"}"#)
        XCTAssertEqual(e.code, "invalid_client")
        XCTAssertEqual(e.message, "Invalid client credentials.")
        XCTAssertTrue(e.extras.isEmpty)
    }

    func testHumanNameIsCamelCased() {
        XCTAssertEqual(err(409, #"{"error":"x","code":"human_engaged","human_name":"Sam"}"#).extras["humanName"] as? String, "Sam")
    }

    func testCodesMatchSharedSpec() throws {
        var dir = URL(fileURLWithPath: #filePath)
        // Walk up to a sibling erghi-sdks checkout's spec if present; skip otherwise.
        var spec: URL?
        for _ in 0..<8 {
            dir.deleteLastPathComponent()
            for rel in ["erghi-sdks/scripts/error-codes.json", "erghi-sdks/.worktrees/error-envelope/scripts/error-codes.json"] {
                let c = dir.appendingPathComponent(rel)
                if FileManager.default.fileExists(atPath: c.path) { spec = c; break }
            }
            if spec != nil { break }
        }
        guard let url = spec else { throw XCTSkip("erghi-sdks spec not found next to this checkout") }
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let expected = Set((json["codes"] as! [String: String]).values)
        XCTAssertEqual(ErghiErrorCodes.all, expected)
    }
}
