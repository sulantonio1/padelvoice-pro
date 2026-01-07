import UIKit
import Capacitor
import UserNotifications
import AVFoundation
import Speech

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    var window: UIWindow?
    var pendingNotificationId: Int?
    var purchaseBridgeSetup = false
    var speechBridgeSetup = false
    var ttsBridgeSetup = false

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        print("🛒 AppDelegate: didFinishLaunchingWithOptions")
        // Imposta il delegate per le notifiche
        UNUserNotificationCenter.current().delegate = self

        // Richiedi permesso microfono e speech recognition
        requestMicrophonePermission()

        // Setup In-App Purchase bridge dopo un breve delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.setupPurchaseBridge()
        }

        // Setup Native Speech bridge dopo un breve delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.setupSpeechBridge()
        }

        // Setup Native TTS bridge dopo un breve delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.setupTTSBridge()
        }

        return true
    }

    // MARK: - Microphone Permission

    private func requestMicrophonePermission() {
        // Richiedi permesso microfono
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            print("🎤 Microphone permission: \(granted ? "granted" : "denied")")

            // Richiedi anche permesso Speech Recognition
            SFSpeechRecognizer.requestAuthorization { status in
                switch status {
                case .authorized:
                    print("🗣️ Speech recognition: authorized")
                case .denied:
                    print("🗣️ Speech recognition: denied")
                case .restricted:
                    print("🗣️ Speech recognition: restricted")
                case .notDetermined:
                    print("🗣️ Speech recognition: not determined")
                @unknown default:
                    print("🗣️ Speech recognition: unknown")
                }
            }
        }
    }

    func applicationWillResignActive(_ application: UIApplication) {
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Quando l'app diventa attiva, invia la notifica pendente al WebView
        if let notificationId = pendingNotificationId {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.sendNotificationToWebView(notificationId: notificationId)
                self.pendingNotificationId = nil
            }
        }
    }

    func applicationWillTerminate(_ application: UIApplication) {
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

    // MARK: - UNUserNotificationCenterDelegate

    // Gestisce il click sulla notifica (quando l'app è in background o chiusa)
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let notificationId = response.notification.request.identifier
        print("[AppDelegate] Notification clicked with ID: \(notificationId)")

        if let id = Int(notificationId) {
            // Salva l'ID per inviarlo quando l'app è pronta
            pendingNotificationId = id

            // Prova a inviare subito (se l'app è già attiva)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.sendNotificationToWebView(notificationId: id)
            }
        }

        completionHandler()
    }

    // Mostra la notifica anche quando l'app è in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    // MARK: - Helper

    private func sendNotificationToWebView(notificationId: Int, retryCount: Int = 0) {
        guard let rootVC = window?.rootViewController as? CAPBridgeViewController else {
            print("[AppDelegate] Could not get CAPBridgeViewController, retry \(retryCount)")
            // Riprova dopo un po'
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.sendNotificationToWebView(notificationId: notificationId, retryCount: retryCount + 1)
                }
            }
            return
        }

        // Verifica che il WebView sia caricato controllando se la funzione esiste
        let checkJs = "typeof window.onNotificationClicked === 'function'"
        rootVC.webView?.evaluateJavaScript(checkJs) { result, error in
            if let isReady = result as? Bool, isReady {
                // La funzione esiste, invia la notifica
                let js = "window.onNotificationClicked(\(notificationId));"
                rootVC.webView?.evaluateJavaScript(js) { _, jsError in
                    if let jsError = jsError {
                        print("[AppDelegate] JS Error: \(jsError)")
                    } else {
                        print("[AppDelegate] Notification sent to WebView successfully")
                        self.pendingNotificationId = nil
                    }
                }
            } else {
                // WebView non ancora pronto, riprova
                print("[AppDelegate] WebView not ready, retry \(retryCount)")
                if retryCount < 15 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.sendNotificationToWebView(notificationId: notificationId, retryCount: retryCount + 1)
                    }
                }
            }
        }
    }

    // MARK: - In-App Purchase Bridge Setup

    private func setupPurchaseBridge(retryCount: Int = 0) {
        print("🛒 AppDelegate: setupPurchaseBridge called (retry: \(retryCount))")

        guard !purchaseBridgeSetup else {
            print("🛒 AppDelegate: Purchase bridge already setup")
            return
        }

        guard let rootVC = window?.rootViewController as? CAPBridgeViewController else {
            print("🛒 AppDelegate: Could not get CAPBridgeViewController, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupPurchaseBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        guard let webView = rootVC.webView else {
            print("🛒 AppDelegate: WebView is nil, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupPurchaseBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        print("🛒 AppDelegate: WebView found, setting up PadelVoicePurchase")

        if #available(iOS 15.0, *) {
            PadelVoicePurchase.shared.setWebView(webView)
            purchaseBridgeSetup = true
            print("🛒 AppDelegate: PadelVoicePurchase bridge setup complete!")
        } else {
            print("🛒 AppDelegate: iOS 15+ required for StoreKit 2")
        }
    }

    // MARK: - Native Speech Bridge Setup

    private func setupSpeechBridge(retryCount: Int = 0) {
        print("🗣️ AppDelegate: setupSpeechBridge called (retry: \(retryCount))")

        guard !speechBridgeSetup else {
            print("🗣️ AppDelegate: Speech bridge already setup")
            return
        }

        guard let rootVC = window?.rootViewController as? CAPBridgeViewController else {
            print("🗣️ AppDelegate: Could not get CAPBridgeViewController, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupSpeechBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        guard let webView = rootVC.webView else {
            print("🗣️ AppDelegate: WebView is nil, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupSpeechBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        print("🗣️ AppDelegate: WebView found, setting up PadelVoiceSpeech")

        if #available(iOS 14.0, *) {
            PadelVoiceSpeech.shared.setWebView(webView)
            speechBridgeSetup = true
            print("🗣️ AppDelegate: PadelVoiceSpeech bridge setup complete!")
        } else {
            print("🗣️ AppDelegate: iOS 14+ required for native speech")
        }
    }

    // MARK: - Native TTS Bridge Setup

    private func setupTTSBridge(retryCount: Int = 0) {
        print("🔊 AppDelegate: setupTTSBridge called (retry: \(retryCount))")

        guard !ttsBridgeSetup else {
            print("🔊 AppDelegate: TTS bridge already setup")
            return
        }

        guard let rootVC = window?.rootViewController as? CAPBridgeViewController else {
            print("🔊 AppDelegate: Could not get CAPBridgeViewController, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupTTSBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        guard let webView = rootVC.webView else {
            print("🔊 AppDelegate: WebView is nil, retry \(retryCount)")
            if retryCount < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setupTTSBridge(retryCount: retryCount + 1)
                }
            }
            return
        }

        print("🔊 AppDelegate: WebView found, setting up PadelVoiceTTS")

        if #available(iOS 14.0, *) {
            PadelVoiceTTS.shared.setWebView(webView)
            ttsBridgeSetup = true
            print("🔊 AppDelegate: PadelVoiceTTS bridge setup complete!")
        } else {
            print("🔊 AppDelegate: iOS 14+ required for native TTS")
        }
    }
}
