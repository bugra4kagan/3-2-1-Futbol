import Foundation
import DeviceCheck
import CryptoKit
import Capacitor

/**
 * Native iOS Firebase App Check / Apple App Attest bridge.
 * Mirrors Android's PlayIntegrityPlugin contract so Firebase App Check remains
 * non-blocking while enforcement is disabled and ready for production App Attest
 * once Apple Developer + Firebase iOS App (`GoogleService-Info.plist`) are activated.
 */
@objc(AppCheckPlugin)
public class AppCheckPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "AppCheckPlugin"
    public let jsName = "AppCheck"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getFirebaseAppCheckToken", returnType: CAPPluginReturnPromise)
    ]

    private static let keyIdDefaultsKey = "com.futbol321.challenge.appAttestKeyId"

    private func hasGoogleServiceInfo() -> Bool {
        return Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    @objc func isAvailable(_ call: CAPPluginCall) {
        let supported = DCAppAttestService.shared.isSupported
        call.resolve([
            "platform": "ios",
            "sdk": "devicecheck-app-attest",
            "appAttestSupported": supported,
            "hasGoogleServiceInfo": hasGoogleServiceInfo(),
            "enforcementEnabled": false
        ])
    }

    @objc func getFirebaseAppCheckToken(_ call: CAPPluginCall) {
        guard DCAppAttestService.shared.isSupported else {
            call.resolve([
                "ok": false,
                "status": "APP_ATTEST_UNSUPPORTED",
                "error": "Apple App Attest bu cihazda veya Simulator ortamında desteklenmiyor."
            ])
            return
        }

        guard hasGoogleServiceInfo() else {
            call.resolve([
                "ok": false,
                "status": "MISSING_IOS_FIREBASE_CONFIG",
                "error": "iOS Firebase App Check için GoogleService-Info.plist ve App Attest capability gereklidir."
            ])
            return
        }

        // Prepare hardware-backed App Attest key ID (Firebase App Check exchange activates after App Store Connect + Firebase App Check registration)
        if let cachedKeyId = UserDefaults.standard.string(forKey: Self.keyIdDefaultsKey), !cachedKeyId.isEmpty {
            call.resolve([
                "ok": false,
                "status": "APP_ATTEST_KEY_READY_AWAITING_EXCHANGE",
                "keyId": cachedKeyId,
                "error": "App Attest anahtarı hazır; Firebase Console iOS App Check kaydı tamamlandığında etkinleştirilir."
            ])
            return
        }

        DCAppAttestService.shared.generateKey { keyId, error in
            if let error = error {
                call.resolve([
                    "ok": false,
                    "status": "APP_ATTEST_KEY_ERROR",
                    "error": error.localizedDescription
                ])
                return
            }
            guard let keyId = keyId, !keyId.isEmpty else {
                call.resolve([
                    "ok": false,
                    "status": "APP_ATTEST_KEY_EMPTY",
                    "error": "App Attest anahtarı üretilemedi."
                ])
                return
            }
            UserDefaults.standard.set(keyId, forKey: Self.keyIdDefaultsKey)
            call.resolve([
                "ok": false,
                "status": "APP_ATTEST_KEY_READY_AWAITING_EXCHANGE",
                "keyId": keyId,
                "error": "App Attest anahtarı oluşturuldu; Firebase Console iOS App Check kaydı tamamlandığında etkinleştirilir."
            ])
        }
    }
}
