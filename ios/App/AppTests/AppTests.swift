import XCTest
import UIKit
import WebKit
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

    @MainActor
    func testCaptureAppStoreScreenshots() async throws {
        guard ProcessInfo.processInfo.environment["CAPTURE_APPSTORE_SCREENSHOTS"] == "1" else {
            return
        }

        let outDir = ProcessInfo.processInfo.environment["SCREENSHOT_OUT_DIR"] ?? "/tmp/AppStore-Screenshots"
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let window = try await waitForKeyWindow(timeout: 20)
        let webView = try await waitForWebView(in: window, timeout: 20)

        // Wait for initial Capacitor web app mount
        try await Task.sleep(nanoseconds: 2_500_000_000)

        // Seed clean Turkish demo localStorage state so intro/terms/tutorial don't block screenshots
        let seedScript = """
        (function() {
            try {
                localStorage.setItem('hasSeenTutorial_v1', 'true');
                localStorage.setItem('321_terms_accepted_v1', 'true');
                localStorage.setItem('football_language', 'tr');
                const profile = {
                    username: 'Kaptan10',
                    avatarId: 'galatasaray',
                    coins: 1250,
                    leaguePoints: 1450,
                    weeklyPoints: 650,
                    totalPoints: 1450,
                    wins: 24,
                    losses: 6,
                    draws: 2,
                    xp: 3400,
                    level: 12,
                    favoriteTeam: 'Galatasaray'
                };
                localStorage.setItem('football_user_profile', JSON.stringify(profile));
                return 'seeded';
            } catch (e) {
                return 'error:' + e.message;
            }
        })();
        """
        _ = try? await webView.evaluateJavaScript(seedScript)
        webView.reload()
        try await Task.sleep(nanoseconds: 3_000_000_000)

        // Dismiss animated intro if still visible
        if await elementExists(selector: "[data-testid='animated-intro']", in: webView) {
            _ = try? await webView.evaluateJavaScript("""
            (function() {
                const intro = document.querySelector('[data-testid="animated-intro"]');
                if (!intro) return false;
                const btn = intro.querySelector('button');
                if (btn) { btn.click(); return true; }
                intro.click();
                return true;
            })();
            """)
            try await Task.sleep(nanoseconds: 1_500_000_000)
        }

        // 1. Ana menü
        try await waitForSelector("[data-testid='lobby-screen']", in: webView, timeout: 20)
        try await Task.sleep(nanoseconds: 1_000_000_000)
        try captureWindow(window, to: "\(outDir)/01-ana-menu.png")

        // 2. İki Kulüp modu
        try await startBotMatch(minigameTestId: "bot-minigame-two_clubs", in: webView)
        try captureWindow(window, to: "\(outDir)/02-iki-kulup.png")
        try await exitMatchToLobby(in: webView)

        // 3. Futbol XOX
        try await startBotMatch(minigameTestId: "bot-minigame-xox", in: webView)
        try captureWindow(window, to: "\(outDir)/03-futbol-xox.png")
        try await exitMatchToLobby(in: webView)

        // 4. Kariyer Yolu
        try await startBotMatch(minigameTestId: "bot-minigame-career", in: webView)
        try captureWindow(window, to: "\(outDir)/04-kariyer-yolu.png")
        try await exitMatchToLobby(in: webView)

        // 5. Çevrimiçi 1v1
        try await clickSelector("[data-testid='mode-online-btn']", in: webView)
        try await waitForSelector("[data-testid='minigame-selector-modal']", in: webView, timeout: 10)
        try await Task.sleep(nanoseconds: 800_000_000)
        try captureWindow(window, to: "\(outDir)/05-cevrimici-1v1.png")

        // Close modal by clicking backdrop or close button
        _ = try? await webView.evaluateJavaScript("""
        (function() {
            const modal = document.querySelector('[data-testid="minigame-selector-modal"]');
            if (!modal) return false;
            const closeBtn = modal.querySelector('button[aria-label]') || modal.querySelector('button');
            if (closeBtn) { closeBtn.click(); return true; }
            return false;
        })();
        """)
        try await Task.sleep(nanoseconds: 800_000_000)

        // 6. Lig ve sıralama ekranı
        try await clickSelector("[data-testid='nav-tab-league']", in: webView)
        try await waitForSelector("[data-testid='league-view']", in: webView, timeout: 10)
        try await Task.sleep(nanoseconds: 1_200_000_000)
        try captureWindow(window, to: "\(outDir)/06-lig-siralama.png")
    }

    @MainActor
    private func waitForKeyWindow(timeout: TimeInterval) async throws -> UIWindow {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for scene in UIApplication.shared.connectedScenes {
                if let windowScene = scene as? UIWindowScene,
                   let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first {
                    return window
                }
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        XCTFail("Key UIWindow not found")
        throw NSError(domain: "AppTests", code: 1)
    }

    @MainActor
    private func waitForWebView(in window: UIWindow, timeout: TimeInterval) async throws -> WKWebView {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let root = window.rootViewController as? MainViewController, let webView = root.webView {
                return webView
            }
            if let found = findWebView(in: window) {
                return found
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        XCTFail("WKWebView not found in MainViewController")
        throw NSError(domain: "AppTests", code: 2)
    }

    @MainActor
    private func findWebView(in view: UIView) -> WKWebView? {
        if let wv = view as? WKWebView { return wv }
        for sub in view.subviews {
            if let found = findWebView(in: sub) { return found }
        }
        return nil
    }

    @MainActor
    private func elementExists(selector: String, in webView: WKWebView) async -> Bool {
        let js = "Boolean(document.querySelector(\(jsonString(selector))))"
        let result = try? await webView.evaluateJavaScript(js)
        return (result as? Bool) == true
    }

    @MainActor
    private func waitForSelector(_ selector: String, in webView: WKWebView, timeout: TimeInterval) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await elementExists(selector: selector, in: webView) {
                return
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        XCTFail("Timed out waiting for selector: \(selector)")
        throw NSError(domain: "AppTests", code: 3)
    }

    @MainActor
    private func clickSelector(_ selector: String, in webView: WKWebView) async throws {
        try await waitForSelector(selector, in: webView, timeout: 10)
        let js = """
        (function() {
            const el = document.querySelector(\(jsonString(selector)));
            if (!el) return false;
            el.click();
            return true;
        })();
        """
        _ = try await webView.evaluateJavaScript(js)
    }

    @MainActor
    private func startBotMatch(minigameTestId: String, in webView: WKWebView) async throws {
        try await clickSelector("[data-testid='mode-bot-btn']", in: webView)
        try await waitForSelector("[data-testid='\(minigameTestId)']", in: webView, timeout: 10)
        try await clickSelector("[data-testid='\(minigameTestId)']", in: webView)
        try await Task.sleep(nanoseconds: 300_000_000)
        try await clickSelector("[data-testid='bot-start-match-btn']", in: webView)
        // Wait for 3-2-1 countdown to finish and live question/board to appear
        try await Task.sleep(nanoseconds: 4_800_000_000)
    }

    @MainActor
    private func exitMatchToLobby(in webView: WKWebView) async throws {
        try await clickSelector("[data-testid='match-exit-btn']", in: webView)
        try await waitForSelector("[data-testid='confirm-exit-yes-btn']", in: webView, timeout: 10)
        try await clickSelector("[data-testid='confirm-exit-yes-btn']", in: webView)
        try await waitForSelector("[data-testid='lobby-screen']", in: webView, timeout: 15)
        try await Task.sleep(nanoseconds: 600_000_000)
    }

    @MainActor
    private func captureWindow(_ window: UIWindow, to path: String) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        let image = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let pngData = image.pngData() else {
            XCTFail("Failed to encode PNG for \(path)")
            throw NSError(domain: "AppTests", code: 4)
        }
        try pngData.write(to: URL(fileURLWithPath: path))
    }

    private func jsonString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
