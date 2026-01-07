#!/bin/bash

# ================================================
# Script per Upload su App Store Connect
# PadelVoice Pro
# ================================================

set -e

# Configurazione
PROJECT_DIR="/Users/anto/Sviluppo/PadelVoicePro/padel-pwa-v108/ios/App"
SCHEME="App"
BUILD_DIR="/Users/anto/Sviluppo/PadelVoicePro/padel-pwa-v108/build"
ARCHIVE_PATH="$BUILD_DIR/PadelVoicePro.xcarchive"
EXPORT_PATH="$BUILD_DIR/AppStore"
APPLE_ID="sulantonio@gmail.com"
TEAM_ID="4NV9F322QQ"

# Colori per output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}  PadelVoice Pro - Upload App Store Connect${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""

# Crea cartella build se non esiste
mkdir -p "$BUILD_DIR"
mkdir -p "$EXPORT_PATH"

# ================================================
# STEP 1: Crea Archive
# ================================================
echo -e "${YELLOW}[1/3] Creazione Archive...${NC}"
cd "$PROJECT_DIR"

xcodebuild -scheme "$SCHEME" \
    -sdk iphoneos \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    archive \
    | tail -20

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo -e "${RED}Errore: Archive non creato!${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Archive creato: $ARCHIVE_PATH${NC}"
echo ""

# ================================================
# STEP 2: Crea ExportOptions.plist
# ================================================
echo -e "${YELLOW}[2/3] Export IPA per App Store...${NC}"

cat > "$BUILD_DIR/ExportOptions.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>uploadSymbols</key>
    <true/>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>destination</key>
    <string>export</string>
</dict>
</plist>
EOF

xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist" \
    -exportPath "$EXPORT_PATH" \
    -allowProvisioningUpdates \
    | tail -20

IPA_FILE=$(find "$EXPORT_PATH" -name "*.ipa" | head -1)

if [ -z "$IPA_FILE" ]; then
    echo -e "${RED}Errore: IPA non creato!${NC}"
    echo -e "${YELLOW}Prova ad aprire Xcode Organizer per l'export manuale:${NC}"
    echo "open $ARCHIVE_PATH"
    exit 1
fi

echo -e "${GREEN}✓ IPA creato: $IPA_FILE${NC}"
echo ""

# ================================================
# STEP 3: Upload su App Store Connect
# ================================================
echo -e "${YELLOW}[3/3] Upload su App Store Connect...${NC}"
echo ""
echo -e "${YELLOW}NOTA: Serve una App-Specific Password!${NC}"
echo "1. Vai su https://appleid.apple.com"
echo "2. Accedi con $APPLE_ID"
echo "3. Sezione 'Password specifiche per le app'"
echo "4. Genera una nuova password"
echo ""

read -p "Inserisci la App-Specific Password: " APP_PASSWORD

if [ -z "$APP_PASSWORD" ]; then
    echo -e "${RED}Password non inserita. Upload annullato.${NC}"
    exit 1
fi

echo ""
echo "Caricamento in corso..."

xcrun altool --upload-app \
    --type ios \
    --file "$IPA_FILE" \
    --username "$APPLE_ID" \
    --password "$APP_PASSWORD"

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}================================================${NC}"
    echo -e "${GREEN}  ✓ Upload completato con successo!${NC}"
    echo -e "${GREEN}================================================${NC}"
    echo ""
    echo "L'app apparirà su App Store Connect entro pochi minuti."
    echo "https://appstoreconnect.apple.com"
else
    echo -e "${RED}Errore durante l'upload.${NC}"
    exit 1
fi
