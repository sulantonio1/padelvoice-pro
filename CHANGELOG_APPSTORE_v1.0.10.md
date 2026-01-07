# PadelVoice Pro - Changelog v1.0.10 (Build 10)

## What's New (App Store)

### Italiano
- Riconoscimento vocale nativo iOS per maggiore affidabilita
- Sintesi vocale nativa iOS con voci di alta qualita
- Miglior supporto per AirPods e dispositivi Bluetooth
- Possibilita di scegliere tra le voci iOS installate
- Risposta vocale alla domanda del terzo set (esperienza completamente hands-free)
- Miglioramenti generali di stabilita e prestazioni

### English
- Native iOS voice recognition for improved reliability
- Native iOS text-to-speech with high-quality voices
- Better support for AirPods and Bluetooth devices
- Choose from installed iOS voices
- Voice response for third set question (fully hands-free experience)
- General stability and performance improvements

### Espanol
- Reconocimiento de voz nativo de iOS para mayor fiabilidad
- Sintesis de voz nativa de iOS con voces de alta calidad
- Mejor soporte para AirPods y dispositivos Bluetooth
- Posibilidad de elegir entre las voces de iOS instaladas
- Respuesta de voz a la pregunta del tercer set (experiencia completamente manos libres)
- Mejoras generales de estabilidad y rendimiento

### Francais
- Reconnaissance vocale native iOS pour une meilleure fiabilite
- Synthese vocale native iOS avec des voix de haute qualite
- Meilleur support pour AirPods et appareils Bluetooth
- Choix parmi les voix iOS installees
- Reponse vocale a la question du troisieme set (experience entierement mains libres)
- Ameliorations generales de stabilite et de performance

### Portugues
- Reconhecimento de voz nativo iOS para maior confiabilidade
- Sintese de voz nativa iOS com vozes de alta qualidade
- Melhor suporte para AirPods e dispositivos Bluetooth
- Possibilidade de escolher entre as vozes iOS instaladas
- Resposta de voz a pergunta do terceiro set (experiencia completamente maos livres)
- Melhorias gerais de estabilidade e desempenho

### Deutsch
- Native iOS-Spracherkennung fur verbesserte Zuverlassigkeit
- Native iOS-Sprachsynthese mit hochwertigen Stimmen
- Bessere Unterstutzung fur AirPods und Bluetooth-Gerate
- Auswahl aus installierten iOS-Stimmen
- Sprachantwort auf die Frage zum dritten Satz (vollstandig freihandige Erfahrung)
- Allgemeine Stabilitaets- und Leistungsverbesserungen

### Suomi
- Natiivi iOS-puheentunnistus parempaan luotettavuuteen
- Natiivi iOS-puhesynteesi korkealaatuisilla aanilla
- Parempi tuki AirPodsille ja Bluetooth-laitteille
- Valitse asennetuista iOS-aanista
- Aanivastaus kolmannen eran kysymykseen (taysin handsfree-kokemus)
- Yleiset vakaus- ja suorituskykyparannukset

---

## Detailed Changes (Internal)

### Native iOS Integration
- Added `PadelVoiceSpeech.swift` - Native speech recognition using SFSpeechRecognizer
- Added `PadelVoiceTTS.swift` - Native text-to-speech using AVSpeechSynthesizer
- Added `PadelVoicePurchase.swift` - StoreKit 2 integration for in-app purchases
- JavaScript bridge for WebView <-> Swift communication

### Voice Recognition
- Native iOS speech recognition (SFSpeechRecognizer) with Web Speech API fallback
- Improved Bluetooth/AirPods microphone support with HFP profile
- Fuzzy matching with Levenshtein distance for team name recognition
- Phonetic normalization for multi-language support
- YES/NO voice commands for third set question

### Text-to-Speech
- Native AVSpeechSynthesizer with voice selection
- Filter for novelty/robotic voices (shows only proper TTS voices)
- Automatic selection of best available voice per language
- Voice info message explaining how to download additional iOS voices

### Anti-Abuse System
- Improved anti-cheat detection (15 consecutive undos)
- Proper reset on new match
- Disables "Continue match" button when triggered
- Clear messaging about free trial deduction

### Bug Fixes
- Fixed Swift concurrency warnings (MainActor, nonisolated)
- Fixed voice selection showing English voice (Emma) for Italian
- Fixed double-counting of matches in anti-abuse system
- Fixed consecutive undos counter not resetting between matches
