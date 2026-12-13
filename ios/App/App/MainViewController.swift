import UIKit
import Capacitor

open class MainViewController: CAPBridgeViewController {

    private static let stadiumGreen = UIColor(red: 13.0 / 255.0, green: 56.0 / 255.0, blue: 34.0 / 255.0, alpha: 1.0)

    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(AppleAuthPlugin())
        bridge?.registerPluginInstance(GoogleAuthPlugin())
        bridge?.registerPluginInstance(AppCheckPlugin())
        bridge?.registerPluginInstance(StoreReviewPlugin())
        bridge?.registerPluginInstance(NativeSharePlugin())
    }

    override open func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.stadiumGreen
        if let webView = self.webView {
            webView.isOpaque = false
            webView.backgroundColor = Self.stadiumGreen
            webView.scrollView.backgroundColor = Self.stadiumGreen
            webView.scrollView.bounces = false
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            webView.allowsBackForwardNavigationGestures = false
        }
    }

    override open var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override open var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override open var shouldAutorotate: Bool {
        return false
    }
}
