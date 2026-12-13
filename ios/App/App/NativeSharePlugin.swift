import Foundation
import UIKit
import Capacitor

/**
 * Native iOS share sheet bridge via UIActivityViewController.
 * Shares generated PNG match cards (from base64) and/or match summary text + public link
 * with safe iPad/iPhone popover anchoring.
 */
@objc(NativeSharePlugin)
public class NativeSharePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "NativeSharePlugin"
    public let jsName = "NativeShare"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "share", returnType: CAPPluginReturnPromise)
    ]

    @objc func share(_ call: CAPPluginCall) {
        let text = call.getString("text")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let urlString = call.getString("url")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let imageBase64 = call.getString("imageBase64")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var items: [Any] = []
        if !imageBase64.isEmpty,
           let data = Data(base64Encoded: imageBase64),
           let image = UIImage(data: data) {
            items.append(image)
        }
        if !text.isEmpty {
            items.append(text)
        } else if let url = URL(string: urlString), url.scheme == "https" {
            items.append(url)
        }

        guard !items.isEmpty else {
            call.resolve([
                "ok": false,
                "code": "EMPTY_SHARE_PAYLOAD",
                "message": "Paylaşılacak içerik bulunamadı."
            ])
            return
        }

        DispatchQueue.main.async {
            guard let presenter = self.bridge?.viewController else {
                call.resolve([
                    "ok": false,
                    "code": "NO_VIEW_CONTROLLER",
                    "message": "Paylaşım ekranı açılamadı."
                ])
                return
            }

            let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = presenter.view
                popover.sourceRect = CGRect(
                    x: presenter.view.bounds.midX,
                    y: presenter.view.bounds.midY,
                    width: 1,
                    height: 1
                )
                popover.permittedArrowDirections = []
            }

            activityVC.completionWithItemsHandler = { _, completed, _, error in
                if let error = error {
                    call.resolve([
                        "ok": false,
                        "code": "SHARE_FAILED",
                        "message": error.localizedDescription
                    ])
                    return
                }
                call.resolve([
                    "ok": completed,
                    "cancelled": !completed
                ])
            }

            presenter.present(activityVC, animated: true, completion: nil)
        }
    }
}
