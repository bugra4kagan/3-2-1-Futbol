import Foundation
import Capacitor
import DeviceCheck
import FirebaseCore
import FirebaseAppCheck

// Register both providers for the iOS app in Firebase. Never issue a debug
// token or grant privileges when the device cannot attest.
private final class GameAttestationFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        if DCAppAttestService.shared.isSupported {
            return AppAttestProvider(app: app)
        }
        guard DCDevice.current.isSupported else { return nil }
        return DeviceCheckProvider(app: app)
    }
}

@objc(AppCheckPlugin)
public class AppCheckPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "AppCheckPlugin"
    public let jsName = "AppCheck"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getFirebaseAppCheckToken", returnType: CAPPluginReturnPromise)
    ]

    static func configure() {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path),
              options.bundleID == Bundle.main.bundleIdentifier,
              FirebaseApp.app() == nil else { return }
        AppCheck.setAppCheckProviderFactory(GameAttestationFactory())
        FirebaseApp.configure(options: options)
    }

    @objc func isAvailable(_ call: CAPPluginCall) {
        let supported = DCAppAttestService.shared.isSupported || DCDevice.current.isSupported
        call.resolve(["available": supported && FirebaseApp.app() != nil])
    }

    @objc func getFirebaseAppCheckToken(_ call: CAPPluginCall) {
        guard let app = FirebaseApp.app(),
              let project = call.getString("projectId"), project == app.options.projectID,
              call.getString("iosAppId", app.options.googleAppID) == app.options.googleAppID else {
            call.reject("iOS Firebase configuration mismatch", "CONFIGURATION_ERROR")
            return
        }
        guard DCAppAttestService.shared.isSupported || DCDevice.current.isSupported else {
            call.reject("Device attestation unavailable", "ATTESTATION_UNAVAILABLE")
            return
        }
        AppCheck.appCheck().token(forcingRefresh: call.getBool("forceRefresh") ?? false) { token, error in
            guard let token = token, token.expirationDate > Date() else {
                call.reject("Firebase App Check failed", "ATTESTATION_FAILED", error)
                return
            }
            call.resolve([
                "ok": true,
                "token": token.token,
                "expireTimeMillis": token.expirationDate.timeIntervalSince1970 * 1000
            ])
        }
    }
}
