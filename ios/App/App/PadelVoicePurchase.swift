import StoreKit
import WebKit

@available(iOS 15.0, *)
@MainActor
class PadelVoicePurchase: NSObject {

    static let shared = PadelVoicePurchase()

    private let productID = "com.padelvoice.pro.premium"
    private var product: Product?
    private var updateListenerTask: Task<Void, Error>?
    private weak var webView: WKWebView?

    private override init() {
        super.init()
        updateListenerTask = listenForTransactions()
        Task {
            await loadProduct()
        }
    }

    deinit {
        updateListenerTask?.cancel()
    }

    // MARK: - Setup

    func setWebView(_ webView: WKWebView) {
        self.webView = webView
        print("🛒 PadelVoicePurchase: setWebView called")
        injectJavaScriptBridge()

        // Check if already purchased
        Task {
            await checkPurchaseStatus()
        }
    }

    private func injectJavaScriptBridge() {
        print("🛒 PadelVoicePurchase: Injecting JavaScript bridge")
        let script = """
        window.PadelVoicePurchase = {
            buyPremium: function() {
                console.log('🛒 JS: buyPremium called');
                window.webkit.messageHandlers.buyPremium.postMessage({});
            },
            restorePurchases: function() {
                console.log('🛒 JS: restorePurchases called');
                window.webkit.messageHandlers.restorePurchases.postMessage({});
            }
        };
        console.log('🛒 PadelVoicePurchase bridge initialized');
        """

        // Add message handlers FIRST (before any script execution)
        webView?.configuration.userContentController.add(self, name: "buyPremium")
        webView?.configuration.userContentController.add(self, name: "restorePurchases")
        print("🛒 PadelVoicePurchase: Message handlers registered")

        // Add for future page loads
        let userScript = WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        webView?.configuration.userContentController.addUserScript(userScript)

        // ALSO inject immediately into current page
        Task { @MainActor in
            do {
                _ = try await webView?.evaluateJavaScript(script)
                print("🛒 PadelVoicePurchase: Bridge injected immediately into current page")
            } catch {
                print("🛒 PadelVoicePurchase: Failed to inject bridge immediately - \(error)")
            }
        }
    }

    // MARK: - Load Product

    private func loadProduct() async {
        print("🛒 PadelVoicePurchase: Loading product \(productID)...")
        do {
            let products = try await Product.products(for: [productID])
            product = products.first
            if let p = product {
                print("🛒 PadelVoicePurchase: Product loaded - \(p.displayName) (\(p.displayPrice))")
                // Invia il prezzo a JavaScript
                notifyProductPrice(p.displayPrice)
            } else {
                print("🛒 PadelVoicePurchase: No product found for ID \(productID)")
            }
        } catch {
            print("🛒 PadelVoicePurchase: Failed to load product - \(error)")
        }
    }

    private func notifyProductPrice(_ price: String) {
        let escapedPrice = price.replacingOccurrences(of: "'", with: "\\'")
        // Salva il prezzo in una variabile globale E chiama il callback se esiste
        executeJS("window.storeKitPrice = '\(escapedPrice)'; if(window.onProductPriceLoaded) window.onProductPriceLoaded('\(escapedPrice)');")
        print("🛒 PadelVoicePurchase: Sent price to JS: \(price)")
    }

    // MARK: - Purchase

    func buyPremium() async {
        print("🛒 PadelVoicePurchase: buyPremium() called")
        guard let product = product else {
            print("🛒 PadelVoicePurchase: Product not available, loading...")
            await loadProduct()
            guard let product = self.product else {
                print("🛒 PadelVoicePurchase: Product still not available after reload")
                notifyPurchaseFailed("Product not available")
                return
            }
            print("🛒 PadelVoicePurchase: Product loaded, proceeding with purchase")
            await purchase(product)
            return
        }
        print("🛒 PadelVoicePurchase: Product available, proceeding with purchase")
        await purchase(product)
    }

    private func purchase(_ product: Product) async {
        print("🛒 PadelVoicePurchase: Starting purchase for \(product.id)...")
        do {
            let result = try await product.purchase()
            print("🛒 PadelVoicePurchase: Purchase result received")

            switch result {
            case .success(let verification):
                print("🛒 PadelVoicePurchase: Purchase success, verifying...")
                let transaction = try checkVerified(verification)
                await transaction.finish()
                print("🛒 PadelVoicePurchase: Transaction finished successfully")
                notifyPurchaseSuccess()

            case .userCancelled:
                print("🛒 PadelVoicePurchase: User cancelled purchase")
                notifyPurchaseCancelled()

            case .pending:
                print("🛒 PadelVoicePurchase: Purchase pending (needs approval)")
                notifyPurchasePending()

            @unknown default:
                print("🛒 PadelVoicePurchase: Unknown purchase result")
                notifyPurchaseFailed("Unknown error")
            }
        } catch {
            print("🛒 PadelVoicePurchase: Purchase failed - \(error)")
            notifyPurchaseFailed(error.localizedDescription)
        }
    }

    // MARK: - Restore

    func restorePurchases() async {
        do {
            try await AppStore.sync()

            for await result in Transaction.currentEntitlements {
                if case .verified(let transaction) = result {
                    if transaction.productID == productID {
                        notifyPurchaseSuccess()
                        print("PadelVoicePurchase: Restored purchase")
                        return
                    }
                }
            }

            notifyRestoreNoProducts()
            print("PadelVoicePurchase: No purchases to restore")
        } catch {
            print("PadelVoicePurchase: Restore failed - \(error)")
            notifyPurchaseFailed(error.localizedDescription)
        }
    }

    // MARK: - Check Purchase Status

    func checkPurchaseStatus() async {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == productID {
                    notifyPurchaseSuccess()
                    print("PadelVoicePurchase: Already purchased")
                    return
                }
            }
        }
    }

    // MARK: - Transaction Listener

    private func listenForTransactions() -> Task<Void, Error> {
        return Task.detached { [weak self] in
            for await result in Transaction.updates {
                switch result {
                case .unverified:
                    print("PadelVoicePurchase: Transaction verification failed")
                case .verified(let transaction):
                    await transaction.finish()
                    await self?.notifyPurchaseSuccess()
                }
            }
        }
    }

    private nonisolated func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }

    // MARK: - JavaScript Callbacks

    private func notifyPurchaseSuccess() {
        executeJS("if(window.onPremiumPurchased) window.onPremiumPurchased();")
    }

    private func notifyPurchaseFailed(_ error: String) {
        let escapedError = error.replacingOccurrences(of: "'", with: "\\'")
        executeJS("if(window.onPremiumPurchaseFailed) window.onPremiumPurchaseFailed('\(escapedError)');")
    }

    private func notifyPurchaseCancelled() {
        executeJS("if(window.onPremiumPurchaseCancelled) window.onPremiumPurchaseCancelled();")
    }

    private func notifyPurchasePending() {
        executeJS("if(window.onPremiumPurchasePending) window.onPremiumPurchasePending();")
    }

    private func notifyRestoreNoProducts() {
        executeJS("if(window.onRestoreNoProducts) window.onRestoreNoProducts();")
    }

    private func executeJS(_ script: String) {
        Task { @MainActor in
            do {
                _ = try await webView?.evaluateJavaScript(script)
            } catch {
                print("PadelVoicePurchase: JS error - \(error)")
            }
        }
    }

    // MARK: - Error

    enum StoreError: Error {
        case failedVerification
    }
}

// MARK: - WKScriptMessageHandler

@available(iOS 15.0, *)
extension PadelVoicePurchase: WKScriptMessageHandler {
    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // WKScriptMessageHandler è sempre chiamato sul main thread
        // Usiamo DispatchQueue.main.async per accedere in modo sicuro alle proprietà del messaggio
        DispatchQueue.main.async {
            let messageName = message.name
            print("🛒 PadelVoicePurchase: Received message: \(messageName)")

            Task { @MainActor in
                switch messageName {
                case "buyPremium":
                    print("🛒 PadelVoicePurchase: Processing buyPremium message")
                    await PadelVoicePurchase.shared.buyPremium()
                case "restorePurchases":
                    print("🛒 PadelVoicePurchase: Processing restorePurchases message")
                    await PadelVoicePurchase.shared.restorePurchases()
                default:
                    print("🛒 PadelVoicePurchase: Unknown message: \(messageName)")
                    break
                }
            }
        }
    }
}
