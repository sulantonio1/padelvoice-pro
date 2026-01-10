# CHANGELOG - Modifiche Post App Store

## Build 24 - Ottimizzazioni e Intro Page

### Ottimizzazioni Performance (Build 24)
- Rimosso Babel runtime (3MB in meno)
- Codice JSX pre-compilato in JavaScript puro
- Avvio app molto più veloce
- Librerie React, ReactDOM, Tailwind ora locali (no CDN)
- Font Inter e Bebas Neue locali
- App funziona completamente offline
- Splash screen blu scuro (#1a1a2e)
- WebView background blu scuro (no flash bianco)

---

## Modifiche Intro Page (10 Gennaio 2026)

### Layout e Posizionamento
- **Elementi resi indipendenti**: ogni elemento può essere spostato senza influenzare gli altri
- `.intro-screen`: cambiato da `align-items: center` a `flex-direction: column` con `margin: auto`
- `.intro-hands-free`: position fixed, top: 70px
- `.intro-loader`: position fixed, bottom: 20px
- `.intro-skip-btn`: position fixed, bottom: 55px, right: 40px

### Animazioni Demo (Simulazione Partita)
- Comandi vocali aggiornati: "Omega!" -> "Punto Omega!", "Delta!" -> "Punto Delta!"
- Tutte le animazioni (bubble-1/2/3, response-1/2/3) ora appaiono nella stessa posizione (top: 30px)
- Score display tutti a bottom: -7%
- Onde sonore spostate a top: 52%

### Tasto SKIP
- Classe `intro-skip-btn` aggiunta al bottone (prima mancava!)
- Stile: riquadro rettangolare con angoli arrotondati (8px)
- Background semi-trasparente, bordo sottile
- Colore testo: rgba(255, 255, 255, 0.45)

### Titolo PADEL VOICE PRO
- Spostato più in alto con marginTop: -25px

### Riduzione "Caos Visivo"
- **100% HANDS FREE**:
  - Pulsazione rallentata da 2s a 4s
  - Text-shadow ridotto (opacity 0.4)

- **Game Score (riquadri punteggio)**:
  - Padding ridotto: 8px 30px (era 10px 40px)
  - Border-radius: 12px (era 15px)
  - Font-size numeri: 22px (era 26px)

- **Linea Laser (intro-loader-bar)**:
  - Width ridotto: 25% (era 35%)
  - Luminosità ridotta: opacity 50%
  - Animazione rallentata: 3s (era 1.8s)

---

## Riepilogo Posizioni Elementi Intro

| Elemento | Posizione |
|----------|-----------|
| 100% HANDS FREE | fixed, top: 70px |
| Voice Bubbles (1/2/3) | absolute, top: 30px, left: 0 |
| App Responses (1/2/3) | absolute, top: 30px, right: 0 |
| Score Displays (1/2/3) | absolute, bottom: -7% |
| Sound Waves | absolute, top: 52% |
| PADEL VOICE PRO | relative, marginTop: -25px |
| SKIP Button | fixed, bottom: 55px, right: 40px |
| Loader Line | fixed, bottom: 20px |

---

Data ultimo aggiornamento: 10 Gennaio 2026, ore 04:07
