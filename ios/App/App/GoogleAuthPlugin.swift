import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import Security
import Capacitor

/**
 * Native iOS Google Sign-In bridge via ASWebAuthenticationSession + PKCE (RFC 8252).
 * Requires an iOS OAuth Client ID (`CLIENT_ID` in GoogleService-Info.plist or `GIDClientID` in Info.plist).
 * Produces an OIDC `idToken` matching Android's GoogleAuthPlugin contract.
 */
@objc(GoogleAuthPlugin)
public class GoogleAuthPlugin: CAPPlugin, CAPBridgedPlugin, ASWebAuthenticationPresentationContextProviding {
    public let identifier = "GoogleAuthPlugin"
    public let jsName = "GoogleAuth"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "signIn", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "signOut", returnType: CAPPluginReturnPromise)
    ]

    private var activeSession: ASWebAuthenticationSession?

    private func resolveIosClientId(explicitClientId: String?) -> String? {
        if let explicit = explicitClientId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !explicit.isEmpty,
           !explicit.contains("$("),
           explicit.hasSuffix(".apps.googleusercontent.com") {
            return explicit
        }
        if let plistPath = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: plistPath) as? [String: Any],
           let cid = dict["CLIENT_ID"] as? String,
           !cid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return cid.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let cid = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
           !cid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !cid.contains("$(") {
            return cid.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private func reversedClientIdScheme(for clientId: String) -> String {
        return clientId.split(separator: ".").reversed().joined(separator: ".")
    }

    @objc func isAvailable(_ call: CAPPluginCall) {
        let clientId = resolveIosClientId(explicitClientId: call.getString("iosClientId"))
        call.resolve([
            "available": clientId != nil,
            "provider": "AuthenticationServices.ASWebAuthenticationSession",
            "configured": clientId != nil
        ])
    }

    @objc func signIn(_ call: CAPPluginCall) {
        guard let clientId = resolveIosClientId(explicitClientId: call.getString("iosClientId")) else {
            call.resolve([
                "ok": false,
                "code": "IOS_GOOGLE_CLIENT_NOT_CONFIGURED",
                "message": "iOS Google girişi için Firebase GoogleService-Info.plist yapılandırması bekleniyor. Apple ile Giriş veya E-posta kullanabilirsin."
            ])
            return
        }

        let callbackScheme = reversedClientIdScheme(for: clientId)
        let redirectUri = "\(callbackScheme):/oauth2redirect/google"
        let codeVerifier = Self.generateCodeVerifier()
        let codeChallenge = Self.base64UrlEncode(Data(SHA256.hash(data: Data(codeVerifier.utf8))))
        let state = UUID().uuidString

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account")
        ]

        guard let authUrl = components.url else {
            call.resolve([
                "ok": false,
                "code": "GOOGLE_AUTH_URL_ERROR",
                "message": "Google giriş bağlantısı oluşturulamadı."
            ])
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let session = ASWebAuthenticationSession(url: authUrl, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                self?.activeSession = nil
                if let error = error {
                    if let webErr = error as? ASWebAuthenticationSessionError, webErr.code == .canceledLogin {
                        call.resolve([
                            "ok": false,
                            "code": "USER_CANCELED",
                            "message": "Google giriş penceresi kapatıldı."
                        ])
                        return
                    }
                    call.resolve([
                        "ok": false,
                        "code": "GOOGLE_AUTH_FAILED",
                        "message": error.localizedDescription
                    ])
                    return
                }

                guard let callbackURL = callbackURL,
                      let comps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let returnedState = comps.queryItems?.first(where: { $0.name == "state" })?.value,
                      returnedState == state,
                      let code = comps.queryItems?.first(where: { $0.name == "code" })?.value,
                      !code.isEmpty else {
                    call.resolve([
                        "ok": false,
                        "code": "GOOGLE_CODE_MISSING",
                        "message": "Google yetkilendirme kodu doğrulanamadı."
                    ])
                    return
                }

                self?.exchangeAuthorizationCode(
                    code: code,
                    clientId: clientId,
                    redirectUri: redirectUri,
                    codeVerifier: codeVerifier,
                    call: call
                )
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.activeSession = session
            session.start()
        }
    }

    @objc func signOut(_ call: CAPPluginCall) {
        call.resolve(["ok": true])
    }

    private func exchangeAuthorizationCode(
        code: String,
        clientId: String,
        redirectUri: String,
        codeVerifier: String,
        call: CAPPluginCall
    ) {
        guard let tokenUrl = URL(string: "https://oauth2.googleapis.com/token") else {
            call.resolve(["ok": false, "code": "TOKEN_URL_ERROR", "message": "Token uç noktası geçersiz."])
            return
        }

        var request = URLRequest(url: tokenUrl)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var bodyComponents = URLComponents()
        bodyComponents.queryItems = [
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "code_verifier", value: codeVerifier)
        ]
        request.httpBody = bodyComponents.percentEncodedQuery?.data(using: .utf8)

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error {
                call.resolve(["ok": false, "code": "TOKEN_EXCHANGE_FAILED", "message": error.localizedDescription])
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let idToken = json["id_token"] as? String,
                  !idToken.isEmpty else {
                call.resolve(["ok": false, "code": "ID_TOKEN_MISSING", "message": "Google ID belirteci alınamadı."])
                return
            }
            call.resolve([
                "ok": true,
                "idToken": idToken
            ])
        }.resume()
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        if let window = self.bridge?.viewController?.view.window {
            return window
        }
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
            return keyWindow
        }
        return ASPresentationAnchor()
    }

    private static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64UrlEncode(Data(bytes))
    }

    private static func base64UrlEncode(_ data: Data) -> String {
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
