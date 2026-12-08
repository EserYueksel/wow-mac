#!/bin/bash
# constants.sh – feste Werte des WoW-Mac-Installers: Version, geprüfte Fremdversionen, Orte, Kennungen.
# Wird von lib/common.sh geladen. Nur Zuweisungen, keine Logik.
# shellcheck disable=SC2034   # die Werte werden in anderen Modulen benutzt

WOWMAC_VERSION="1.4.0"

# ---- feste, getestete Versionen (Prüfsummen von den offiziellen Release-Seiten) ----
UTM_MIN_VERSION="5.0.0"
UTM_VERSION="5.0.8"
UTM_URL="https://github.com/utmapp/UTM/releases/download/v${UTM_VERSION}/UTM.dmg"
UTM_SHA256="7b2d7b2e2a02b3de1757ef19a8f36573e6d9cceae8c8cca0abcbcaa4a852019a"
UTM_TEAM_ID="WDNLXAD4W8"                      # Entwicklerkennung von UTM (Turing Software, LLC)

UBU_IMG="ubuntu-26.04-server-cloudimg-arm64.img"
UBU_REL="https://cloud-images.ubuntu.com/releases/resolute/release-20261016"
UBU_SHA256="8eb876c2ccc4b6ff89e4a65d511815923b285e04503ba465809bf587f763da24"
UBU_FALLBACK="https://cloud-images.ubuntu.com/releases/resolute/release"   # nur falls die feste Version fehlt

HANGOVER_VERSION="11.16"
HANGOVER_SHA256="bdf7d91d67367a3dc6e856be3c6ab16e8d3b9049e7cd197844df20a7e4b45c52"

# ---- Orte auf dem Mac ----
SUPPORT="$HOME/Library/Application Support/WoW-Mac"
CACHE="$HOME/Library/Caches/WoW-Mac"
LOGDIR="$HOME/Library/Logs/WoW-Mac"
STATE="$SUPPORT/state.env"
STATUS="$SUPPORT/status.txt"
APPS_DIR="$HOME/Applications"
# UTM ist eine Sandbox-App: ihre Einstellungen liegen im Container (defaults com.utmapp.UTM erreicht sie nicht)
UTM_PREFS="$HOME/Library/Containers/com.utmapp.UTM/Data/Library/Preferences/com.utmapp.UTM"
UTM_BUNDLE_ID="com.utmapp.UTM"
STARTER_ID="io.github.wowmac.starter"
UNINSTALLER_ID="io.github.wowmac.uninstaller"
INSTALLER_ID="io.github.wowmac.installer"
UNINSTALLER_NAME="WoW-Mac deinstallieren"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# ---- UTM-Einstellungen, die der Installer setzt (SCHLÜSSEL:TYP:WERT) ----
UTM_PREF_KEYS="QEMURendererBackend:int:3 FullScreenAutoCapture:bool:1 WindowFocusAutoCapture:bool:1"

# ---- Dateien, die in die VM gehören (QUELLE-IM-ORDNER-guest:ZIEL-IN-DER-VM) ----
# Eine Liste für alles: cloud-init beim ersten Start (user-data), "Reparieren" (guest_put) und die
# Versionsprüfung lesen dieselbe Zeile. Reihenfolge: Bibliothek zuerst, die Skripte brauchen sie.
GUEST_FILES="wow-common.sh:/usr/local/lib/wow-mac/wow-common.sh
wow-provision:/usr/local/sbin/wow-provision
wow-start:/usr/local/bin/wow-start
wow-launch:/usr/local/bin/wow-launch
wow-resize:/usr/local/bin/wow-resize
wow-maus-reparieren:/usr/local/bin/wow-maus-reparieren
wow-desktop-trust:/usr/local/bin/wow-desktop-trust
wow-doctor:/usr/local/sbin/wow-doctor
wow-tastenwaechter:/usr/local/sbin/wow-tastenwaechter"

# ---- Zeiten (Sekunden) ----
PROVISION_MAX_S=5400          # Einrichtung in der VM: harte Obergrenze (90 Minuten)
PROVISION_STALL_S=1200        # ... und Stillstandswache: 20 Minuten ohne neue Protokollzeile = abgebrochen
AGENT_WAIT_TRIES=120          # Warten auf den Gastagenten nach dem VM-Start (× 2 s)

GUI=0
TOTAL_STEPS=10
