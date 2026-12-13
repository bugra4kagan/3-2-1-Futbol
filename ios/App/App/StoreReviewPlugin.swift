import Foundation
import UIKit
import StoreKit
import Capacitor

/**
 * Native iOS App Store rating bridge.
 * Uses StoreKit SKStoreReviewController for in-app rating when available and
 * safely opens the official App Store review URL when provided for live builds.
 */
@objc(StoreReviewPlugin)
public class StoreReviewPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "StoreReviewPlugin"
    public let jsName = "StoreReview"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "requestReview", returnType: CAPPluginReturnPromise)
    ]

    @objc func requestReview(_ call: CAPPluginCall) {
        let storeUrlString = call.getString("storeUrl")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        DispatchQueue.main.async {
            if let url = URL(string: storeUrlString),
               url.scheme == "https",
               let host = url.host,
               host.hasSuffix("apple.com") {
                UIApplication.shared.open(url, options: [:]) { opened in
                    if opened {
                        call.resolve([
                            "ok": true,
                            "method": "app_store_url"
                        ])
                    } else {
                        self.presentStoreKitPrompt(call: call)
                    }
                }
                return
            }
            self.presentStoreKitPrompt(call: call)
        }
    }

    private func presentStoreKitPrompt(call: CAPPluginCall) {
        if let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) {
            SKStoreReviewController.requestReview(in: windowScene)
            call.resolve([
                "ok": true,
                "method": "storekit_in_app_review"
            ])
            return
        }
        call.resolve([
            "ok": false,
            "code": "NO_ACTIVE_SCENE",
            "message": "App Store değerlendirme ekranı açılamadı."
        ])
    }
}
