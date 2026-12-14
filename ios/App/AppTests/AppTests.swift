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
            throw XCTSkip("App Store capture is only enabled by the Simulator workflow")
        }

        let documents = try FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let outDir = documents.appendingPathComponent("AppStore-Screenshots-Raw", isDirectory: true).path
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let window = try await waitForKeyWindow(timeout: 20)
        let webView = try await waitForWebView(in: window, timeout: 20)

        let introStart = "[data-testid='animated-intro'] button[aria-label='Oyuna Başla']"
        try await waitForSelector(introStart, in: webView, timeout: 45)
        _ = try await webView.evaluateJavaScript("""
        localStorage.setItem('hasSeenTutorial_v1', 'true');
        localStorage.setItem('app_language_v1', 'tr');
        localStorage.setItem('football_user_profile', JSON.stringify({
            name: 'Kaptan10', avatar: 'ball', favoriteClubId: 'galatasaray'
        }));
        true;
        """)
        webView.reload()
        try await waitForNavigation(in: webView)
        try await clickSelector(introStart, in: webView)

        // 1. Ana menü
        try await waitForSelector("[data-testid='lobby-screen']", in: webView, timeout: 20)
        try await waitForSelector("[data-testid='mode-bot-btn']", in: webView, timeout: 10)
        try await prepareCapture(in: webView)
        try captureWindow(window, to: "\(outDir)/01-ana-menu.png")

        // 2. İki Kulüp modu
        try await startBotMatch(minigameTestId: "two_clubs", in: webView)
        try await prepareCapture(in: webView)
        try captureWindow(window, to: "\(outDir)/02-iki-kulup.png")
        try await exitMatchToLobby(in: webView)

        // 3. Futbol XOX
        try await startBotMatch(minigameTestId: "xox", in: webView)
        try await prepareCapture(in: webView)
        try captureWindow(window, to: "\(outDir)/03-futbol-xox.png")
        try await exitMatchToLobby(in: webView)

        // 4. Kariyer Yolu
        try await startBotMatch(minigameTestId: "career", in: webView)
        try await prepareCapture(in: webView)
        try captureWindow(window, to: "\(outDir)/04-kariyer-yolu.png")
        try await exitMatchToLobby(in: webView)

        // 5. Çevrimiçi 1v1
        try await clickSelector("[data-testid='mode-online-btn']", in: webView)
        try await waitForSelector("[data-testid='minigame-selector-modal']", in: webView, timeout: 10)
        try await waitForSelector("[data-testid='minigame-option-xox']", in: webView, timeout: 10)
        try await prepareCapture(in: webView)
        try captureWindow(window, to: "\(outDir)/05-cevrimici-1v1.png")
        try await clickSelector("[data-testid='minigame-selector-modal'] button[aria-label='Kapat']", in: webView)

        // 6. Lig ve sıralama ekranı
        try await clickSelector("[data-testid='nav-tab-league']", in: webView)
        try await waitForSelector("[data-testid='league-view']", in: webView, timeout: 10)
        try await waitForSelector("[data-testid='league-row-1']", in: webView, timeout: 15)
        try await prepareCapture(in: webView)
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
    private func waitForNavigation(in webView: WKWebView) async throws {
        let deadline = Date().addingTimeInterval(30)
        try await Task.sleep(nanoseconds: 500_000_000)
        while webView.isLoading && Date() < deadline {
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        if webView.isLoading {
            throw NSError(domain: "AppStoreCapture", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "Capacitor navigation did not finish"
            ])
        }
    }

    @MainActor
    private func prepareCapture(in webView: WKWebView) async throws {
        _ = try await webView.evaluateJavaScript("document.activeElement?.blur(); true;")
        webView.endEditing(true)
        try await Task.sleep(nanoseconds: 500_000_000)
        let state = try await webView.evaluateJavaScript("""
        (() => {
            const visible = selector => [...document.querySelectorAll(selector)].some(el => {
                const style = getComputedStyle(el);
                return el.getClientRects().length && style.visibility !== 'hidden' &&
                    style.display !== 'none' && Number(style.opacity) > 0.05;
            });
            if (document.documentElement.lang !== 'tr') return 'language';
            if (visible('[data-keyboard-open="true"]') ||
                (window.visualViewport && window.innerHeight - visualViewport.height > 90)) return 'keyboard';
            if (visible('[data-testid="countdown-overlay"], [data-testid="brand-loading-fallback"], [aria-busy="true"]'))
                return 'loading';
            if (visible('[data-testid="offline-status-banner"], [data-testid="online-error-banner"], [data-testid="disconnect-grace-banner"]') ||
                document.body.innerText.includes('Oyun geçici bir hatayla karşılaştı.')) return 'error';
            return 'ready';
        })()
        """)
        guard state as? String == "ready" else {
            throw NSError(domain: "AppStoreCapture", code: 6, userInfo: [
                NSLocalizedDescriptionKey: "Screen failed readiness check: \(state ?? "unknown")"
            ])
        }
    }

    @MainActor
    private func startBotMatch(minigameTestId: String, in webView: WKWebView) async throws {
        try await clickSelector("[data-testid='mode-bot-btn']", in: webView)
        try await clickSelector("[data-testid='bot-diff-easy']", in: webView)
        try await clickSelector("[data-testid='bot-minigame-\(minigameTestId)']", in: webView)
        try await clickSelector("[data-testid='bot-start-match-btn']", in: webView)
        let selectors = [
            "two_clubs": "[data-testid='single-player-view']",
            "xox": "[data-testid='xox-cell-0-0']",
            "career": "[data-testid='career-vertical-timeline']"
        ]
        let selector = try XCTUnwrap(selectors[minigameTestId])
        try await waitForSelector(selector, in: webView, timeout: 20)
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline {
            let ready = try await webView.evaluateJavaScript("""
            Boolean(document.querySelector(\(jsonString(selector)))) &&
            !document.querySelector('[data-testid="countdown-overlay"]')
            """)
            if (ready as? Bool) == true { return }
            try await Task.sleep(nanoseconds: 150_000_000)
        }
        throw NSError(domain: "AppStoreCapture", code: 7, userInfo: [
            NSLocalizedDescriptionKey: "Round did not become active: \(minigameTestId)"
        ])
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
        var rendered = false
        let image = renderer.image { _ in
            rendered = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard rendered, let pngData = image.pngData() else {
            XCTFail("Failed to encode PNG for \(path)")
            throw NSError(domain: "AppTests", code: 4)
        }
        try pngData.write(to: URL(fileURLWithPath: path), options: .atomic)
        print("Captured Turkish Simulator screen: \(URL(fileURLWithPath: path).lastPathComponent)")
    }

    private func jsonString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
