import XCTest
@testable import App

final class AppTests: XCTestCase {

    func testBundleMetadataAndVersionMatchRelease() throws {
        let bundle = Bundle(for: MainViewController.self)
        let info = try XCTUnwrap(bundle.infoDictionary)

        XCTAssertEqual(bundle.bundleIdentifier, "com.futbol321.challenge")
        XCTAssertEqual(info["CFBundleShortVersionString"] as? String, "1.2.0")
        XCTAssertEqual(info["CFBundleVersion"] as? String, "1")
        XCTAssertEqual(info["ITSAppUsesNonExemptEncryption"] as? Bool, false)
        XCTAssertEqual(info["UIRequiresFullScreen"] as? Bool, true)

        let orientations = info["UISupportedInterfaceOrientations"] as? [String] ?? []
        XCTAssertEqual(orientations, ["UIInterfaceOrientationPortrait"])
    }

    func testPrivacyManifestBundledAndTrackingDisabled() throws {
        let bundle = Bundle(for: MainViewController.self)
        let privacyUrl = try XCTUnwrap(
            bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "PrivacyInfo.xcprivacy must be bundled in App.app"
        )
        let data = try Data(contentsOf: privacyUrl)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        let trackingDomains = plist["NSPrivacyTrackingDomains"] as? [String] ?? ["unexpected"]
        XCTAssertTrue(trackingDomains.isEmpty)

        let accessedApis = plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
        XCTAssertTrue(
            accessedApis.contains(where: {
                ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults"
            }),
            "PrivacyInfo.xcprivacy must declare UserDefaults reason CA92.1"
        )
    }

    func testNoAdMobOrTrackingPromptsInInfoPlist() throws {
        let bundle = Bundle(for: MainViewController.self)
        let info = try XCTUnwrap(bundle.infoDictionary)

        XCTAssertNil(info["GADApplicationIdentifier"], "AdMob must not be configured in closed-test iOS build")
        XCTAssertNil(info["NSUserTrackingUsageDescription"], "ATT tracking prompt must not exist while ads/tracking are disabled")
        XCTAssertNil(info["SKAdNetworkItems"], "SKAdNetworkItems must not exist while ads are disabled")
    }

    func testNativePluginsInstantiateCleanly() {
        let applePlugin = AppleAuthPlugin()
        XCTAssertEqual(applePlugin.jsName, "AppleAuth")

        let googlePlugin = GoogleAuthPlugin()
        XCTAssertEqual(googlePlugin.jsName, "GoogleAuth")

        let appCheckPlugin = AppCheckPlugin()
        XCTAssertEqual(appCheckPlugin.jsName, "AppCheck")

        let storeReviewPlugin = StoreReviewPlugin()
        XCTAssertEqual(storeReviewPlugin.jsName, "StoreReview")

        let nativeSharePlugin = NativeSharePlugin()
        XCTAssertEqual(nativeSharePlugin.jsName, "NativeShare")
    }
}
