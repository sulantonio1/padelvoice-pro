# Confronto Riconoscimento Vocale: Build 8 vs Build 10

Data: 2026-01-07

## Architettura

| Versione | Tecnologia |
|----------|------------|
| Build 8 | Web Speech API (webkitSpeechRecognition) |
| Build 10 | Native iOS (SFSpeechRecognizer) + Web Speech API fallback |

---

## Cose che funzionano ugualmente

| Funzionalita | Build 8 | Build 10 |
|--------------|---------|----------|
| Anti-feedback (ignora mentre TTS parla) | isSpeakingRef.current | isSpeakingRef.current |
| Fuzzy matching (Levenshtein Distance) | Si | Si |
| Normalizzazione fonetica | Si | Si |
| Match consonantico | Si | Si |
| Comandi: punto, annulla, risultato, tempo, servizio | Si | Si |
| Supporto 7 lingue (IT, EN, ES, FR, PT, DE, FI) | Si | Si |
| knownTranscriptions per lingua | Si | Si |
| Riavvio automatico del riconoscimento | Si (in JS onend) | Si (in Swift restartRecognition) |

---

## Differenze da valutare

| Aspetto | Build 8 (Web) | Build 10 (Native) |
|---------|---------------|-------------------|
| Cooldown comandi | Separati: POINT=2.5s, RESULT=3s, UNDO=3s | Unico: 2.5s per tutti |
| Suono conferma | Non esplicito nel loop | playConfirmSound() + delay 425ms |
| Tracking transcript | lastProcessedCommand + lastProcessedTime | lastTranscriptLength (solo nuove parti) |
| False Positives | Lista dettagliata per lingua | Solo nel fallback Web |

---

## PROBLEMA CRITICO RISOLTO

### Comandi YES/NO per il terzo set

**Stato iniziale**: I comandi yes/no per rispondere alla domanda "Vuoi giocare il terzo set?" erano implementati SOLO nel fallback Web Speech, NON nel riconoscimento nativo iOS.

**Impatto**: Se l'utente arrivava a 1-1 nei set e l'app chiedeva "Vuoi giocare il terzo set?", non poteva rispondere vocalmente usando il riconoscimento nativo. Doveva toccare lo schermo.

**Soluzione implementata (2026-01-07)**: Aggiunto nel handler nativo (linee 6319-6321 e 6417-6435):
- yesWords: ['si', 'certo', 'ok', 'continua', 'yes', 'sure', 'continue', 'claro', 'oui', 'sim', 'ja', 'kylla', 'joo', 'giochiamo', ...]
- noWords: ['no', 'fine', 'termina', 'basta', 'stop', 'end', 'finish', 'done', 'fin', 'non', 'nao', 'nein', 'ei', 'loppu', 'finita']
- Controllo showThirdSetOptionRef.current con PRIORITA' (prima degli altri comandi)
- Chiamate a confirmThirdSetFromVoice() / declineThirdSetFromVoice() con playConfirmSound()

---

## Miglioramenti futuri (opzionali)

1. **False Positives nel Native**
   - Il fallback Web ha falsePositives per ogni lingua
   - Il Native non ce l'ha (ma ha matching piu stretto con findPuntoTeam)

2. **Cooldown separati**
   - Potresti voler differenziare i cooldown come in Build 8
   - Ma il cooldown unico funziona bene per la maggior parte dei casi

---

## File modificati

### Build 10 - Native Speech
- `/ios/App/App/PadelVoiceSpeech.swift` - Riconoscimento vocale nativo iOS
- `/ios/App/App/PadelVoiceTTS.swift` - Text-to-Speech nativo iOS
- `/ios/App/App/public/index.html` - App principale con handler JS

### Build 8 - Web Speech (riferimento)
- `/padel-pwa-v108/index_v108_backup_20260103_2233_ULTIMA_VERSIONE_FUNZIONANTE.html`

---

## Note tecniche

### Native Speech (iOS SFSpeechRecognizer)
- Usa SFSpeechAudioBufferRecognitionRequest
- Supporta Bluetooth HFP per microfono
- Riavvio automatico gestito in Swift (restartRecognition)
- Bridge JS tramite WKScriptMessageHandler

### Web Speech API (fallback)
- recognition.continuous = true
- recognition.interimResults = true
- Riavvio in onend se isListening = true
