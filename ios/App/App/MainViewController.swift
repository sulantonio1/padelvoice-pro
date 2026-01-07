import UIKit
import Capacitor

class MainViewController: CAPBridgeViewController {

    override open func capacitorDidLoad() {
        print("🛒 MainViewController: capacitorDidLoad called")

        // Setup In-App Purchase bridge
        if #available(iOS 15.0, *) {
            if let webView = self.webView {
                print("🛒 MainViewController: WebView found, setting up PadelVoicePurchase")
                PadelVoicePurchase.shared.setWebView(webView)
            } else {
                print("🛒 MainViewController: ERROR - WebView is nil!")
            }
        } else {
            print("🛒 MainViewController: iOS 15+ required for StoreKit 2")
        }
    }
}
