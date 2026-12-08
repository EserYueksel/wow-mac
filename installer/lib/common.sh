#!/bin/bash
# common.sh – lädt alle Module des WoW-Mac-Installers (macOS, /bin/bash 3.2). Einziger Einstieg:
#   HERE=…/installer; . "$HERE/lib/common.sh"
# Die Reihenfolge zählt: Konstanten zuerst, dann Protokoll/Zustand, dann die Bausteine, zuletzt die Befehle.
#
#   constants.sh     Version, geprüfte Fremdversionen, Orte, Kennungen, Zeiten
#   logging.sh       Protokoll, Fortschrittsdatei, die(), Sperre, Schritte
#   state.sh         state.env lesen und schreiben
#   util.sh          Prüfsummen, Versionsvergleich, Namen, Download, Spielordner prüfen
#   utm.sh           UTM und VM per AppleScript steuern, UTM-Einstellungen
#   guest.sh         Dateien/Befehle in der VM über den Gastagenten, Warten auf die Einrichtung
#   seed.sh          cloud-init-Startdaten (user-data, seed.iso)
#   apps.sh          Tastatur/Sprache erkennen, Symbole, Start-Apps bauen, Dock
#   cmd-*.sh         die Befehle: preflight, install, repair, uninstall, status/selftest/doctor

WOWMAC_LIB=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
HERE=${HERE:-$(cd "$WOWMAC_LIB/.." && pwd -P)}

# shellcheck source=installer/lib/constants.sh
. "$WOWMAC_LIB/constants.sh"
# shellcheck source=installer/lib/logging.sh
. "$WOWMAC_LIB/logging.sh"
# shellcheck source=installer/lib/state.sh
. "$WOWMAC_LIB/state.sh"
# shellcheck source=installer/lib/util.sh
. "$WOWMAC_LIB/util.sh"
# shellcheck source=installer/lib/utm.sh
. "$WOWMAC_LIB/utm.sh"
# shellcheck source=installer/lib/guest.sh
. "$WOWMAC_LIB/guest.sh"
# shellcheck source=installer/lib/seed.sh
. "$WOWMAC_LIB/seed.sh"
# shellcheck source=installer/lib/apps.sh
. "$WOWMAC_LIB/apps.sh"
# shellcheck source=installer/lib/cmd-preflight.sh
. "$WOWMAC_LIB/cmd-preflight.sh"
# shellcheck source=installer/lib/cmd-install.sh
. "$WOWMAC_LIB/cmd-install.sh"
# shellcheck source=installer/lib/cmd-repair.sh
. "$WOWMAC_LIB/cmd-repair.sh"
# shellcheck source=installer/lib/cmd-uninstall.sh
. "$WOWMAC_LIB/cmd-uninstall.sh"
# shellcheck source=installer/lib/cmd-status.sh
. "$WOWMAC_LIB/cmd-status.sh"

mkdir -p "$SUPPORT" "$CACHE" "$LOGDIR"
