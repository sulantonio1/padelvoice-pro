import Foundation
import AVFoundation
import WebKit

@available(iOS 14.0, *)
@MainActor
class PadelVoiceTTS: NSObject, AVSpeechSynthesizerDelegate {

    static let shared = PadelVoiceTTS()

    private let synthesizer = AVSpeechSynthesizer()
    private weak var webView: WKWebView?
    private var currentLanguage: String = "it-IT"
    private var selectedVoiceIdentifier: String?
    private var didNotifyWillEnd: Bool = false
    private var currentUtteranceLength: Int = 0

    // Language mapping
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
        synthesizer.delegate = self
        print("🔊 PadelVoiceTTS: Initialized")

        // Log available Italian voices
        let italianVoices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("it") }
        print("🔊 Available Italian voices:")
        for voice in italianVoices {
            let quality = voice.quality == .enhanced ? "⭐ ENHANCED" : "standard"
            print("🔊   - \(voice.name) (\(voice.language)) [\(quality)]")
        }
        if italianVoices.isEmpty {
            print("🔊   ⚠️ No Italian voices found!")
        }
    }

    // MARK: - Setup

    func setWebView(_ webView: WKWebView) {
        self.webView = webView
        print("🔊 PadelVoiceTTS: WebView set")

        // Register message handlers
        let contentController = webView.configuration.userContentController
        contentController.add(LeakAvoiderTTS(delegate: self), name: "nativeSpeak")
        contentController.add(LeakAvoiderTTS(delegate: self), name: "nativeGetVoices")
        contentController.add(LeakAvoiderTTS(delegate: self), name: "nativeSetVoice")
        contentController.add(LeakAvoiderTTS(delegate: self), name: "nativeStopSpeaking")

        // Inject JavaScript bridge
        injectJavaScriptBridge()

        print("🔊 PadelVoiceTTS: Setup complete")
    }

    // MARK: - JavaScript Bridge

    private func injectJavaScriptBridge() {
        let script = """
        (function() {
            console.log('🔊 Injecting Native TTS Bridge...');

            window.NativeTTS = {
                isAvailable: true,

                // Parla il testo
                speak: function(text, lang, rate, pitch, volume) {
                    console.log('🔊 NativeTTS.speak:', text);
                    window.webkit.messageHandlers.nativeSpeak.postMessage({
                        text: text,
                        language: lang || 'it',
                        rate: rate || 0.5,
                        pitch: pitch || 1.0,
                        volume: volume || 1.0
                    });
                },

                // Ottieni lista voci disponibili
                getVoices: function() {
                    console.log('🔊 NativeTTS.getVoices()');
                    window.webkit.messageHandlers.nativeGetVoices.postMessage({});
                },

                // Imposta voce per identificatore
                setVoice: function(identifier) {
                    console.log('🔊 NativeTTS.setVoice:', identifier);
                    window.webkit.messageHandlers.nativeSetVoice.postMessage({identifier: identifier});
                },

                // Ferma la sintesi
                stop: function() {
                    window.webkit.messageHandlers.nativeStopSpeaking.postMessage({});
                },

                // Callbacks (chiamate da Swift)
                onVoicesLoaded: null,
                onSpeakStart: null,
                onSpeakEnd: null,
                onSpeakWillEnd: null,

                _onVoicesLoaded: function(voices) {
                    console.log('🔊 NativeTTS voices loaded:', voices.length);
                    if (this.onVoicesLoaded) {
                        this.onVoicesLoaded(voices);
                    }
                },

                _onSpeakStart: function() {
                    if (this.onSpeakStart) {
                        this.onSpeakStart();
                    }
                },

                _onSpeakEnd: function() {
                    if (this.onSpeakEnd) {
                        this.onSpeakEnd();
                    }
                },

                _onSpeakWillEnd: function() {
                    if (this.onSpeakWillEnd) {
                        this.onSpeakWillEnd();
                    }
                }
            };

            console.log('🔊 Native TTS Bridge ready!');
        })();
        """

        // Add as UserScript
        let userScript = WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        webView?.configuration.userContentController.addUserScript(userScript)
        print("🔊 TTS JS Bridge added as UserScript")

        // Execute immediately
        webView?.evaluateJavaScript(script) { _, error in
            if let error = error {
                print("🔊 TTS JS Bridge injection error: \(error)")
            } else {
                print("🔊 TTS JS Bridge injected immediately")
            }
        }

        // Re-inject after delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.webView?.evaluateJavaScript(script) { _, error in
                if error == nil {
                    print("🔊 TTS JS Bridge re-injected after delay")
                }
            }
        }
    }

    // MARK: - TTS Functions

    func speak(text: String, language: String = "it", rate: Float = 0.5, pitch: Float = 1.0, volume: Float = 1.0) {
        // Stop any current speech
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let fullLanguage = languageMap[language] ?? "it-IT"
        currentLanguage = fullLanguage

        let utterance = AVSpeechUtterance(string: text)

        // Reset flag per notifica anticipata
        didNotifyWillEnd = false
        currentUtteranceLength = text.count

        // Select voice - priorità: voce selezionata > migliore per lingua
        var voiceSource = "default"
        if let voiceId = selectedVoiceIdentifier {
            print("🔊 Trying selected voice identifier: \(voiceId)")
            if let voice = AVSpeechSynthesisVoice(identifier: voiceId) {
                utterance.voice = voice
                voiceSource = "selected"
                print("🔊 Using selected voice: \(voice.name)")
            } else {
                print("🔊 ⚠️ Selected voice identifier invalid, falling back to best voice")
                utterance.voice = findBestVoice(for: fullLanguage)
                voiceSource = "fallback"
            }
        } else {
            print("🔊 No voice selected, finding best voice for \(fullLanguage)")
            utterance.voice = findBestVoice(for: fullLanguage)
            voiceSource = "auto"
        }

        // Rate: AVSpeechSynthesizer uses 0.0-1.0
        utterance.rate = rate
        utterance.pitchMultiplier = pitch
        utterance.volume = volume

        print("🔊 Speaking: '\(text)' | voice: \(utterance.voice?.name ?? "none") (\(voiceSource)) | rate: \(utterance.rate)")

        synthesizer.speak(utterance)
    }

    private func findBestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let langPrefix = String(language.prefix(2))

        // Preferred voices by language (premium/enhanced first)
        let preferredNames: [String: [String]] = [
            "it": ["Federica", "Alice", "Luca", "Paola", "Elsa"],
            "en": ["Samantha", "Karen", "Daniel", "Moira", "Tessa"],
            "es": ["Monica", "Paulina", "Jorge", "Diego"],
            "fr": ["Amelie", "Audrey", "Thomas"],
            "pt": ["Luciana", "Joana", "Felipe"],
            "de": ["Anna", "Helena", "Markus"],
            "fi": ["Satu", "Onni"]
        ]

        let preferred = preferredNames[langPrefix] ?? []

        // First try to find enhanced/premium voice
        for name in preferred {
            if let voice = voices.first(where: {
                $0.language.hasPrefix(langPrefix) &&
                $0.name.contains(name) &&
                $0.quality == .enhanced
            }) {
                print("🔊 Found enhanced voice: \(voice.name)")
                return voice
            }
        }

        // Then try any preferred voice
        for name in preferred {
            if let voice = voices.first(where: {
                $0.language.hasPrefix(langPrefix) && $0.name.contains(name)
            }) {
                print("🔊 Found preferred voice: \(voice.name)")
                return voice
            }
        }

        // Fallback to any voice for this language
        if let voice = voices.first(where: { $0.language.hasPrefix(langPrefix) }) {
            print("🔊 Using fallback voice: \(voice.name)")
            return voice
        }

        return AVSpeechSynthesisVoice(language: language)
    }

    func getAvailableVoices() -> [[String: Any]] {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        print("🔊 Getting available voices: \(voices.count) total")
        let result = voices.map { voice in
            [
                "identifier": voice.identifier,
                "name": voice.name,
                "language": voice.language,
                "quality": voice.quality == .enhanced ? "enhanced" : "default"
            ]
        }
        // Log prime 5 voci per debug
        for (index, voice) in voices.prefix(5).enumerated() {
            print("🔊 Voice[\(index)]: \(voice.name) (\(voice.language)) id=\(voice.identifier)")
        }
        return result
    }

    func setVoice(identifier: String) {
        // Verifica che l'identifier sia valido
        if let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            selectedVoiceIdentifier = identifier
            print("🔊 Voice set to: \(voice.name) (\(identifier))")
        } else {
            print("🔊 ⚠️ Invalid voice identifier: \(identifier)")
            // Prova a cercare per nome
            let voices = AVSpeechSynthesisVoice.speechVoices()
            if let matchingVoice = voices.first(where: { $0.identifier == identifier }) {
                selectedVoiceIdentifier = matchingVoice.identifier
                print("🔊 Found matching voice: \(matchingVoice.name)")
            } else {
                print("🔊 ❌ No matching voice found for identifier: \(identifier)")
                selectedVoiceIdentifier = nil
            }
        }
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    // MARK: - JavaScript Notifications

    private func notifyVoicesLoaded(_ voices: [[String: Any]]) {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: voices),
              let jsonString = String(data: jsonData, encoding: .utf8) else { return }

        let escapedJson = jsonString.replacingOccurrences(of: "'", with: "\\'")
        executeJS("if(window.NativeTTS) window.NativeTTS._onVoicesLoaded(JSON.parse('\(escapedJson)'));")
    }

    private func notifySpeakStart() {
        executeJS("if(window.NativeTTS) window.NativeTTS._onSpeakStart();")
    }

    private func notifySpeakEnd() {
        executeJS("if(window.NativeTTS) window.NativeTTS._onSpeakEnd();")
    }

    private func notifySpeakWillEnd() {
        executeJS("if(window.NativeTTS) window.NativeTTS._onSpeakWillEnd();")
    }

    private func executeJS(_ script: String) {
        Task { @MainActor in
            do {
                _ = try await self.webView?.evaluateJavaScript(script)
            } catch {
                print("🔊 JS execution error: \(error)")
            }
        }
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        print("🔊 Speech started")
        Task { @MainActor in
            self.notifySpeakStart()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        print("🔊 Speech finished")
        Task { @MainActor in
            self.notifySpeakEnd()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        print("🔊 Speech cancelled")
        Task { @MainActor in
            self.notifySpeakEnd()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        Task { @MainActor in
            // Se siamo all'ultima parte del testo (ultimi 30% o ultimi 5 caratteri), notifica willEnd
            let endPosition = characterRange.location + characterRange.length
            let totalLength = self.currentUtteranceLength
            let remaining = totalLength - endPosition

            // Notifica quando mancano pochi caratteri (max 5) o siamo oltre il 70%
            if !self.didNotifyWillEnd && (remaining <= 5 || Float(endPosition) / Float(max(totalLength, 1)) >= 0.7) {
                self.didNotifyWillEnd = true
                print("🔊 Speech will end soon (position: \(endPosition)/\(totalLength))")
                self.notifySpeakWillEnd()
            }
        }
    }
}

// MARK: - WKScriptMessageHandler

@available(iOS 14.0, *)
extension PadelVoiceTTS: WKScriptMessageHandler {
    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // WKScriptMessageHandler è sempre chiamato sul main thread
        // Usiamo DispatchQueue.main.async per accedere in modo sicuro alle proprietà del messaggio
        DispatchQueue.main.async {
            let messageName = message.name
            let messageBody = message.body as? [String: Any]

            print("🔊 Received message: \(messageName)")

            Task { @MainActor in
                switch messageName {
                case "nativeSpeak":
                    if let body = messageBody,
                       let text = body["text"] as? String {
                        let language = body["language"] as? String ?? "it"
                        let rate = (body["rate"] as? NSNumber)?.floatValue ?? 0.5
                        let pitch = (body["pitch"] as? NSNumber)?.floatValue ?? 1.0
                        let volume = (body["volume"] as? NSNumber)?.floatValue ?? 1.0
                        PadelVoiceTTS.shared.speak(text: text, language: language, rate: rate, pitch: pitch, volume: volume)
                    }

                case "nativeGetVoices":
                    let voices = PadelVoiceTTS.shared.getAvailableVoices()
                    PadelVoiceTTS.shared.notifyVoicesLoaded(voices)

                case "nativeSetVoice":
                    if let body = messageBody,
                       let identifier = body["identifier"] as? String {
                        PadelVoiceTTS.shared.setVoice(identifier: identifier)
                    }

                case "nativeStopSpeaking":
                    PadelVoiceTTS.shared.stopSpeaking()

                default:
                    break
                }
            }
        }
    }
}

// MARK: - Leak Avoider

class LeakAvoiderTTS: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}
