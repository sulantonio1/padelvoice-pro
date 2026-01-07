import Foundation
import Speech
import AVFoundation
import WebKit

@available(iOS 14.0, *)
class PadelVoiceSpeech: NSObject, SFSpeechRecognizerDelegate {

    static let shared = PadelVoiceSpeech()

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    private weak var webView: WKWebView?
    private var currentLanguage: String = "it-IT"
    private var isListening = false

    // Supported languages mapping
    private let languageMap: [String: String] = [
        "it": "it-IT",
        "en": "en-US",
        "es": "es-ES",
        "fr": "fr-FR",
        "pt": "pt-BR",
        "de": "de-DE",
        "fi": "fi-FI"
    ]

    private override init() {
        super.init()
        setupSpeechRecognizer(language: "it-IT")
    }

    // MARK: - Setup

    func setWebView(_ webView: WKWebView) {
        self.webView = webView
        print("🗣️ PadelVoiceSpeech: WebView set")

        // Register message handlers
        let contentController = webView.configuration.userContentController
        contentController.add(LeakAvoider(delegate: self), name: "startNativeSpeech")
        contentController.add(LeakAvoider(delegate: self), name: "stopNativeSpeech")
        contentController.add(LeakAvoider(delegate: self), name: "setNativeSpeechLanguage")

        // Inject JavaScript bridge
        injectJavaScriptBridge()

        print("🗣️ PadelVoiceSpeech: Setup complete")
    }

    private func setupSpeechRecognizer(language: String) {
        let locale = Locale(identifier: language)
        speechRecognizer = SFSpeechRecognizer(locale: locale)
        speechRecognizer?.delegate = self
        currentLanguage = language
        print("🗣️ SpeechRecognizer setup for: \(language)")
    }

    // MARK: - JavaScript Bridge

    private func injectJavaScriptBridge() {
        let script = """
        (function() {
            console.log('🗣️ Injecting Native Speech Bridge...');

            window.NativeSpeech = {
                isAvailable: true,
                isListening: false,

                onResult: null,
                onError: null,
                onStart: null,
                onEnd: null,

                start: function(lang) {
                    console.log('🗣️ NativeSpeech.start(' + lang + ')');
                    this.isListening = true;
                    window.webkit.messageHandlers.startNativeSpeech.postMessage({language: lang || 'it'});
                },

                stop: function() {
                    console.log('🗣️ NativeSpeech.stop()');
                    this.isListening = false;
                    window.webkit.messageHandlers.stopNativeSpeech.postMessage({});
                },

                setLanguage: function(lang) {
                    console.log('🗣️ NativeSpeech.setLanguage(' + lang + ')');
                    window.webkit.messageHandlers.setNativeSpeechLanguage.postMessage({language: lang});
                },

                // Called from Swift
                _onResult: function(transcript, isFinal) {
                    console.log('🗣️ NativeSpeech result: ' + transcript + ' (final: ' + isFinal + ')');
                    if (this.onResult) {
                        this.onResult(transcript, isFinal);
                    }
                },

                _onError: function(error) {
                    console.log('🗣️ NativeSpeech error: ' + error);
                    if (this.onError) {
                        this.onError(error);
                    }
                },

                _onStart: function() {
                    console.log('🗣️ NativeSpeech started');
                    this.isListening = true;
                    if (this.onStart) {
                        this.onStart();
                    }
                },

                _onEnd: function() {
                    console.log('🗣️ NativeSpeech ended');
                    this.isListening = false;
                    if (this.onEnd) {
                        this.onEnd();
                    }
                }
            };

            console.log('🗣️ Native Speech Bridge ready!');
        })();
        """

        // Metodo 1: Aggiungi come UserScript per persistenza
        let userScript = WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        webView?.configuration.userContentController.addUserScript(userScript)
        print("🗣️ JS Bridge added as UserScript")

        // Metodo 2: Esegui subito per pagine già caricate
        webView?.evaluateJavaScript(script) { _, error in
            if let error = error {
                print("🗣️ JS Bridge immediate injection error: \(error)")
            } else {
                print("🗣️ JS Bridge injected immediately")
            }
        }

        // Metodo 3: Re-inietta dopo un delay per sicurezza
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.webView?.evaluateJavaScript(script) { _, error in
                if error == nil {
                    print("🗣️ JS Bridge re-injected after delay")
                }
            }
        }
    }

    // MARK: - Speech Recognition

    private var hasWarmedUp = false

    func startListening(language: String = "it", retryCount: Int = 0) {
        // Map short language code to full locale
        let fullLanguage = languageMap[language] ?? "it-IT"

        // Update recognizer if language changed
        if fullLanguage != currentLanguage {
            setupSpeechRecognizer(language: fullLanguage)
        }

        guard let speechRecognizer = speechRecognizer, speechRecognizer.isAvailable else {
            print("🗣️ Speech recognizer not available")
            notifyError("Speech recognizer not available")
            return
        }

        // Stop any existing recognition
        cleanupRecognition()
        isListening = false

        // WARM UP: La prima volta, forza un ciclo start/stop per resettare l'audio session
        // Questo simula quello che succede "naturalmente" al secondo tap
        if !hasWarmedUp {
            print("🗣️ Warming up audio session for Bluetooth...")
            hasWarmedUp = true

            // Configura e avvia brevemente l'audio per resettare il routing
            let audioSession = AVAudioSession.sharedInstance()
            do {
                try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [
                    .defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .mixWithOthers
                ])
                try audioSession.setActive(true)

                // Avvia e ferma subito l'audio engine per "svegliare" il Bluetooth
                audioEngine.prepare()
                try audioEngine.start()
                audioEngine.stop()

                try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                print("🗣️ Warm up complete")
            } catch {
                print("🗣️ Warm up error (ignored): \(error)")
            }
        }

        // Ora avvia il riconoscimento vero
        do {
            try startRecognition()
            isListening = true
            notifyStart()
            print("🗣️ Started listening in \(fullLanguage)")
        } catch {
            print("🗣️ Failed to start recognition (attempt \(retryCount + 1)): \(error)")

            if retryCount < 3 {
                print("🗣️ Retrying in 0.3 seconds...")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    self?.startListening(language: language, retryCount: retryCount + 1)
                }
            } else {
                notifyError("Could not start speech recognition. Please try again.")
            }
        }
    }

    private func startRecognition() throws {
        // Configure audio session - IMPORTANTE per Bluetooth
        let audioSession = AVAudioSession.sharedInstance()

        // Reset audio session per Bluetooth
        do {
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
            print("🗣️ Audio session reset")
        } catch {
            // Ignora errore, può succedere se la sessione non era attiva
        }

        // Usa .voiceChat mode per migliore supporto Bluetooth HFP (microfono)
        // .allowBluetooth abilita HFP (Hands-Free Profile) per microfono Bluetooth
        // .allowBluetoothA2DP abilita A2DP per output audio di alta qualità
        do {
            try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [
                .defaultToSpeaker,
                .allowBluetoothHFP,     // HFP per microfono Bluetooth
                .allowBluetoothA2DP,    // A2DP per output
                .mixWithOthers
            ])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            print("🗣️ Audio session configured for Bluetooth")
        } catch {
            print("🗣️ Audio session error: \(error.localizedDescription)")
            // Riprova con configurazione base
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
            try audioSession.setActive(true)
        }

        // Create recognition request
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()

        guard let recognitionRequest = recognitionRequest else {
            throw NSError(domain: "PadelVoiceSpeech", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to create recognition request"])
        }

        recognitionRequest.shouldReportPartialResults = true

        // On-device recognition (già disponibile su iOS 14+)
        recognitionRequest.requiresOnDeviceRecognition = false

        // Start recognition task
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }

            var isFinal = false

            if let result = result {
                let transcript = result.bestTranscription.formattedString
                isFinal = result.isFinal
                self.notifyResult(transcript: transcript, isFinal: isFinal)
            }

            if let error = error {
                print("🗣️ Recognition error: \(error.localizedDescription)")
            }

            if error != nil || isFinal {
                if self.isListening && isFinal {
                    self.restartRecognition()
                }
            }
        }

        // Configure audio input con protezione per Bluetooth
        let inputNode = audioEngine.inputNode

        // IMPORTANTE: Usa il formato hardware nativo per evitare format mismatch con Bluetooth
        // Bluetooth HFP usa tipicamente 16000 Hz, mentre il device usa 48000 Hz
        // Usando il formato hardware direttamente evitiamo il crash
        let hardwareFormat = inputNode.inputFormat(forBus: 0)

        print("🗣️ Hardware format: \(hardwareFormat.sampleRate)Hz, \(hardwareFormat.channelCount) channels")

        // Verifica che il sample rate sia valido (non 0)
        guard hardwareFormat.sampleRate > 0 else {
            print("🗣️ Invalid audio format - sample rate is 0. Bluetooth may not be ready.")
            throw NSError(domain: "PadelVoiceSpeech", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid audio format - Bluetooth not ready"])
        }

        // Usa il formato hardware nativo - questo risolve il format mismatch con Bluetooth
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: hardwareFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()
        print("🗣️ Audio engine started with \(hardwareFormat.sampleRate)Hz")
    }

    private func restartRecognition() {
        // Brief delay before restart
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, self.isListening else { return }

            self.cleanupRecognition()

            do {
                try self.startRecognition()
                print("🗣️ Recognition restarted")
            } catch {
                print("🗣️ Failed to restart recognition: \(error)")
                self.notifyError(error.localizedDescription)
            }
        }
    }

    func stopListening() {
        isListening = false
        cleanupRecognition()
        notifyEnd()
        print("🗣️ Stopped listening")
    }

    private func cleanupRecognition() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)

        recognitionRequest?.endAudio()
        recognitionRequest = nil

        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - JavaScript Notifications

    private func notifyResult(transcript: String, isFinal: Bool) {
        let escapedTranscript = transcript.replacingOccurrences(of: "'", with: "\\'")
        executeJS("if(window.NativeSpeech) window.NativeSpeech._onResult('\(escapedTranscript)', \(isFinal));")
    }

    private func notifyError(_ error: String) {
        let escapedError = error.replacingOccurrences(of: "'", with: "\\'")
        executeJS("if(window.NativeSpeech) window.NativeSpeech._onError('\(escapedError)');")
    }

    private func notifyStart() {
        executeJS("if(window.NativeSpeech) window.NativeSpeech._onStart();")
    }

    private func notifyEnd() {
        executeJS("if(window.NativeSpeech) window.NativeSpeech._onEnd();")
    }

    private func executeJS(_ script: String) {
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(script) { _, error in
                if let error = error {
                    print("🗣️ JS execution error: \(error)")
                }
            }
        }
    }

    // MARK: - SFSpeechRecognizerDelegate

    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        print("🗣️ Speech recognizer availability changed: \(available)")
        if !available && isListening {
            stopListening()
            notifyError("Speech recognition became unavailable")
        }
    }
}

// MARK: - WKScriptMessageHandler

@available(iOS 14.0, *)
extension PadelVoiceSpeech: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        print("🗣️ Received message: \(message.name)")

        switch message.name {
        case "startNativeSpeech":
            if let body = message.body as? [String: Any],
               let language = body["language"] as? String {
                startListening(language: language)
            } else {
                startListening()
            }

        case "stopNativeSpeech":
            stopListening()

        case "setNativeSpeechLanguage":
            if let body = message.body as? [String: Any],
               let language = body["language"] as? String {
                let fullLanguage = languageMap[language] ?? "it-IT"
                setupSpeechRecognizer(language: fullLanguage)
            }

        default:
            break
        }
    }
}

// MARK: - Leak Avoider (prevents retain cycle with WKUserContentController)

class LeakAvoider: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}
