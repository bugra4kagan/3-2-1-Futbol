import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import Security
import Capacitor

@objc(AppleAuthPlugin)
public class AppleAuthPlugin: CAPPlugin, CAPBridgedPlugin, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    public let identifier = "AppleAuthPlugin"
    public let jsName = "AppleAuth"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "signIn", returnType: CAPPluginReturnPromise)
    ]

    private var pendingCall: CAPPluginCall?
    private var currentRawNonce: String?
    private var activeController: ASAuthorizationController?

    @objc func isAvailable(_ call: CAPPluginCall) {
        call.resolve([
            "available": true,
            "provider": "AuthenticationServices.ASAuthorizationAppleIDProvider"
        ])
    }

    @objc func signIn(_ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let existing = self.pendingCall {
                existing.resolve([
                    "ok": false,
                    "code": "USER_CANCELED",
                    "message": "Yeni bir Apple giriş isteği başlatıldı."
                ])
                self.pendingCall = nil
            }

            let rawNonce = self.randomNonceString()
            let hashedNonce = self.sha256Hex(rawNonce)
            self.currentRawNonce = rawNonce
            self.pendingCall = call

            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = hashedNonce

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.activeController = controller
            controller.performRequests()
        }
    }

    public func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let window = self.bridge?.viewController?.view.window {
            return window
        }
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
            return keyWindow
        }
        return ASPresentationAnchor()
    }

    public func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        defer {
            self.pendingCall = nil
            self.currentRawNonce = nil
            self.activeController = nil
        }
        guard let call = self.pendingCall else { return }

        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8),
              !idToken.isEmpty else {
            call.resolve([
                "ok": false,
                "code": "APPLE_TOKEN_MISSING",
                "message": "Apple kimlik doğrulama belirteci alınamadı."
            ])
            return
        }

        var fullNameParts: [String] = []
        if let given = credential.fullName?.givenName, !given.isEmpty {
            fullNameParts.append(given)
        }
        if let family = credential.fullName?.familyName, !family.isEmpty {
            fullNameParts.append(family)
        }
        let displayName = fullNameParts.joined(separator: " ")

        var result: [String: Any] = [
            "ok": true,
            "idToken": idToken,
            "rawNonce": self.currentRawNonce ?? "",
            "user": credential.user
        ]
        if let email = credential.email, !email.isEmpty {
            result["email"] = email
        }
        if !displayName.isEmpty {
            result["displayName"] = displayName
        }
        call.resolve(result)
    }

    public func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        defer {
            self.pendingCall = nil
            self.currentRawNonce = nil
            self.activeController = nil
        }
        guard let call = self.pendingCall else { return }

        if let authErr = error as? ASAuthorizationError, authErr.code == .canceled {
            call.resolve([
                "ok": false,
                "code": "USER_CANCELED",
                "message": "Apple ile giriş iptal edildi."
            ])
            return
        }

        call.resolve([
            "ok": false,
            "code": "APPLE_AUTH_FAILED",
            "message": error.localizedDescription
        ])
    }

    private func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            if status != errSecSuccess {
                return UUID().uuidString.replacingOccurrences(of: "-", with: "")
            }
            for random in randoms {
                if remaining == 0 { break }
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remaining -= 1
                }
            }
        }
        return result
    }

    private func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }
}
