import Flutter
import UIKit
import XCTest

// Part 6 (I1/I2): run on an iPhone simulator by .github/workflows/ios.yml.
// These tests run inside the app, so Bundle.main is Simplek itself.
class RunnerTests: XCTestCase {

  private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

  func testAppIdentity() {
    // The bundle ID can't change after the first upload to App Store Connect.
    XCTAssertEqual(Bundle.main.bundleIdentifier, "in.simplek.app")
    XCTAssertEqual(info["CFBundleDisplayName"] as? String, "Simplek")
  }

  func testPermissionTextsInPlainWords() {
    XCTAssertEqual(info["NSFaceIDUsageDescription"] as? String, "Unlock Simplek with Face ID")
    for key in ["NSCameraUsageDescription", "NSPhotoLibraryUsageDescription",
                "NSPhotoLibraryAddUsageDescription"] {
      let text = info[key] as? String ?? ""
      XCTAssertFalse(text.isEmpty, key)
    }
    XCTAssertEqual(info["UIFileSharingEnabled"] as? Bool, true)
  }

  func testLinksOpenTheApp() {
    // Sign-up, invite and reset links come back as simplek://login-callback/.
    let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
    let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    XCTAssertTrue(schemes.contains("simplek"))
    // WhatsApp and SMS buttons (invites, sharing).
    let queries = info["LSApplicationQueriesSchemes"] as? [String] ?? []
    XCTAssertTrue(queries.contains("whatsapp"))
    XCTAssertTrue(queries.contains("sms"))
  }

  func testNoUnusedBackgroundModes() {
    // Background app refresh isn't built yet; declaring it unused fails review.
    XCTAssertNil(info["UIBackgroundModes"])
  }
}
