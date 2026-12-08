#!/bin/bash
# apps.sh – alles, was auf dem Mac sichtbar ist: Tastatur/Sprache des Macs erkennen, Symbole zeichnen,
# Start- und Deinstallations-App bauen (osacompile), Dock-Einträge. Wird von lib/common.sh geladen.

# ---- Tastatur, Sprache und Zeitzone des Macs für die VM übernehmen ----
# kbd_map NAME -> setzt XKB_L/XKB_V/WINE_KBD; Rückgabe 0 = eindeutiges Länderlayout, 1 = nur Annahme
# shellcheck disable=SC2034   # die Werte lesen seed.sh und cmd-install.sh
kbd_map() {
  case "$(printf '%s' "$1" | tr -d ' ')" in
    German|German-DIN-2137)          XKB_L="de"; XKB_V="mac";    WINE_KBD=00000407 ;;
    SwissGerman)                     XKB_L="ch"; XKB_V="de_mac"; WINE_KBD=00000807 ;;
    SwissFrench)                     XKB_L="ch"; XKB_V="fr_mac"; WINE_KBD=0000100c ;;
    Austrian)                        XKB_L="at"; XKB_V="mac";    WINE_KBD=00000c07 ;;
    British|British-PC)              XKB_L="gb"; XKB_V="mac";    WINE_KBD=00000809 ;;
    French|French-PC|French-numerical) XKB_L="fr"; XKB_V="mac";  WINE_KBD=0000040c ;;
    Spanish|Spanish-ISO)             XKB_L="es"; XKB_V="mac";    WINE_KBD=0000040a ;;
    Italian|Italian-Pro)             XKB_L="it"; XKB_V="mac";    WINE_KBD=00000410 ;;
    Dutch)                           XKB_L="nl"; XKB_V="mac";    WINE_KBD=00000413 ;;
    Swedish|Swedish-Pro)             XKB_L="se"; XKB_V="mac";    WINE_KBD=0000041d ;;
    Danish)                          XKB_L="dk"; XKB_V="mac";    WINE_KBD=00000406 ;;
    Norwegian)                       XKB_L="no"; XKB_V="mac";    WINE_KBD=00000414 ;;
    Finnish)                         XKB_L="fi"; XKB_V="mac";    WINE_KBD=0000040b ;;
    Portuguese)                      XKB_L="pt"; XKB_V="mac";    WINE_KBD=00000816 ;;
    Polish|PolishPro)                XKB_L="pl"; XKB_V="";       WINE_KBD=00000415 ;;
    Turkish|Turkish-QWERTY|Turkish-QWERTY-PC) XKB_L="tr"; XKB_V=""; WINE_KBD=0000041f ;;
    US|U.S.|USInternational-PC)      XKB_L="us"; XKB_V="mac";    WINE_KBD=00000409 ;;
    ABC-QWERTZ)                      XKB_L="de"; XKB_V="mac";    WINE_KBD=00000407 ;;   # QWERTZ-Tastatur ohne Länderlayout
    ABC-AZERTY)                      XKB_L="fr"; XKB_V="mac";    WINE_KBD=0000040c ;;
    *)                               XKB_L="us"; XKB_V="mac";    WINE_KBD=00000409; return 1 ;;
  esac
  return 0
}

# locale_for_lang SPRACHKÜRZEL -> setzt LOCALE und LANGPACK (Sprachpaket der VM, leer für Englisch)
# shellcheck disable=SC2034
locale_for_lang() {
  local lang=$1
  case "$lang" in
    de) LOCALE=de_DE.UTF-8 ;; fr) LOCALE=fr_FR.UTF-8 ;; es) LOCALE=es_ES.UTF-8 ;; it) LOCALE=it_IT.UTF-8 ;;
    nl) LOCALE=nl_NL.UTF-8 ;; pl) LOCALE=pl_PL.UTF-8 ;; pt) LOCALE=pt_PT.UTF-8 ;; sv) LOCALE=sv_SE.UTF-8 ;;
    da) LOCALE=da_DK.UTF-8 ;; fi) LOCALE=fi_FI.UTF-8 ;; tr) LOCALE=tr_TR.UTF-8 ;;
    *)  LOCALE=en_US.UTF-8; lang=en ;;
  esac
  LANGPACK=""; [ "$lang" != en ] && LANGPACK="  - language-pack-$lang"
  return 0
}

detect_locale() {   # setzt KBD_NAME, XKB_L, XKB_V, WINE_KBD, LOCALE, LANGPACK, TZ_NAME
  local names n first="" lang
  names=$( { defaults read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID 2>/dev/null | sed 's/.*\.//'
             for k in AppleSelectedInputSources AppleEnabledInputSources; do
               defaults read com.apple.HIToolbox "$k" 2>/dev/null | sed -n 's/.*"KeyboardLayout Name" = "\{0,1\}\([^";]*\)"\{0,1\};.*/\1/p'
             done; } | awk 'NF && !seen[$0]++')
  KBD_NAME=""
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    [ -n "$first" ] || first=$n
    if kbd_map "$n"; then KBD_NAME=$n; break; fi
  done <<EOF2
$names
EOF2
  if [ -z "$KBD_NAME" ]; then KBD_NAME=${first:-unbekannt}; kbd_map "$KBD_NAME"; fi
  lang=$(defaults read -g AppleLanguages 2>/dev/null | sed -n 's/^ *"\{0,1\}\([a-zA-Z]*\).*/\1/p' | grep -v '^$' | head -1)
  [ -n "$lang" ] || { lang=$(defaults read -g AppleLocale 2>/dev/null); lang=${lang%%_*}; }
  locale_for_lang "$lang"
  TZ_NAME=$(readlink /etc/localtime 2>/dev/null | sed 's|.*/zoneinfo/||')
  [ -n "$TZ_NAME" ] || TZ_NAME=UTC
}

# ---- Dock ----
dock_add() {   # APP-PFAD
  local u; u="file://$(urlpath "$1")/"
  defaults read com.apple.dock persistent-apps 2>/dev/null | grep -qF "$u" && return 0
  defaults write com.apple.dock persistent-apps -array-add "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>$u</string><key>_CFURLStringType</key><integer>15</integer></dict></dict></dict>"
  killall Dock 2>/dev/null; return 0
}
dock_remove() {   # APP-PFAD
  local u t i changed=0 v; u="file://$(urlpath "$1")/"
  t=$(mktemp /tmp/wowmac-dock.XXXXXX) || return 0
  defaults export com.apple.dock "$t" 2>/dev/null || { rm -f "$t"; return 0; }
  i=0
  while v=$(/usr/libexec/PlistBuddy -c "Print :persistent-apps:$i:tile-data:file-data:_CFURLString" "$t" 2>/dev/null) || \
        /usr/libexec/PlistBuddy -c "Print :persistent-apps:$i" "$t" >/dev/null 2>&1; do
    if [ "$v" = "$u" ]; then /usr/libexec/PlistBuddy -c "Delete :persistent-apps:$i" "$t"; changed=1; else i=$((i+1)); fi
    v=""
  done
  [ "$changed" = 1 ] && defaults import com.apple.dock "$t" && killall Dock 2>/dev/null
  rm -f "$t"; return 0
}

# ---- Symbole ----
make_icns() {   # PNG ICNS
  local src=$1 out=$2 dir s
  dir=$(mktemp -d /tmp/wowmac-icon.XXXXXX) || return 1
  mkdir -p "$dir/wow.iconset"
  for s in 16 32 128 256 512; do
    sips -s format png -z $s $s "$src" --out "$dir/wow.iconset/icon_${s}x${s}.png" >/dev/null 2>&1
    sips -s format png -z $((s*2)) $((s*2)) "$src" --out "$dir/wow.iconset/icon_${s}x${s}@2x.png" >/dev/null 2>&1
  done
  rm -f "$out"; iconutil -c icns "$dir/wow.iconset" -o "$out" 2>/dev/null
  rm -rf "$dir"; [ -s "$out" ]
}
# Symbol der Start-Apps: WoW-Symbol auf einer Kachel im macOS-Raster, Variante "leistung" mit grünem Blitz.
make_app_icon() {   # QUELLE(icns/png) VARIANTE ZIEL.icns
  local src=$1 variant=$2 out=$3 t
  t=$(mktemp -d /tmp/wowmac-icon.XXXXXX) || return 1
  if osascript -l JavaScript "$HERE/lib/make-icon.js" "$src" "$t/icon.png" "$variant" >/dev/null 2>"$t/err" && [ -s "$t/icon.png" ]; then
    make_icns "$t/icon.png" "$out"
  else
    log "   Symbol ($variant) nicht gezeichnet: $(head -c 200 "$t/err")"; rm -f "$out"
  fi
  rm -rf "$t"; [ -s "$out" ]
}

# ---- Apps aus AppleScript-Vorlagen ----
build_applet() {   # VORLAGE ZIEL BUNDLE-ID [ICNS] [SKALIERUNG]
  local src=$1 app=$2 bid=$3 icns=${4:-} scale=${5:-1} tmp
  tmp="$SUPPORT/build-$(basename "$app" .app).applescript"
  sed -e "s|__VMNAME__|$(sed_esc "$VM_NAME")|g" -e "s|__APPNAME__|$(sed_esc "$APP_NAME")|g" \
      -e "s|__ENGINE__|$(sed_esc "$SUPPORT/app/installer/wowmac.sh")|g" \
      -e "s|__UNINSTALLER__|$(sed_esc "$UNINSTALLER_NAME")|g" -e "s|__SCALE__|$scale|g" "$src" > "$tmp" || return 1
  case "$(basename "$src")" in starter.*) ;; *) cat "$(dirname "$src")/progress.applescript.inc" >> "$tmp";; esac
  xattr -w com.apple.TextEncoding "utf-8;134217984" "$tmp" 2>/dev/null
  rm -rf "$app"
  osacompile -o "$app" "$tmp" || return 1
  rm -f "$tmp"
  local P="$app/Contents/Info.plist"
  if [ -n "$icns" ] && [ -f "$icns" ]; then
    cp "$icns" "$app/Contents/Resources/applet.icns"
    # Seit macOS 26 legt osacompile ein Assets.car mit dem Standardsymbol (Schriftrolle) bei,
    # das applet.icns überdeckt -> entfernen und das Symbol fest auf applet.icns setzen
    rm -f "$app/Contents/Resources/Assets.car"
    /usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$P" 2>/dev/null
    /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile applet" "$P" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string applet" "$P"
  fi
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $bid" "$P" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $bid" "$P"
  /usr/libexec/PlistBuddy -c "Set :CFBundleName $(basename "$app" .app)" "$P" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :CFBundleName string $(basename "$app" .app)" "$P"
  /usr/libexec/PlistBuddy -c "Add :NSAppleEventsUsageDescription string 'Steuert UTM, um die WoW-VM zu starten.'" "$P" 2>/dev/null
  /usr/libexec/PlistBuddy -c "Add :WoWMacVersion string $WOWMAC_VERSION" "$P" 2>/dev/null
  codesign --force --deep --sign - "$app" >/dev/null 2>&1
  touch "$app"
  "$LSREGISTER" -f "$app" >/dev/null 2>&1   # Symbol sofort neu einlesen
  return 0
}

is_our_app() { [ "$(defaults read "$1/Contents/Info.plist" CFBundleIdentifier 2>/dev/null)" = "$2" ]; }
app_version() { defaults read "$1/Contents/Info.plist" WoWMacVersion 2>/dev/null; }

# Sucht eine schon vorhandene App dieses Namens: erst der vermerkte Pfad, dann ~/Applications,
# dann /Applications (Nutzer verschieben Apps gern dorthin), zuletzt per Spotlight. Ohne das legt
# eine Reparatur ein zweites Paar Apps samt zweitem Dock-Eintrag an (gesehen am 02.12.).
find_existing_app() {   # NAME [VERMERKTER_PFAD]
  local name=$1 merk=${2:-} p
  [ -n "$merk" ] && [ -d "$merk" ] && { printf '%s' "$merk"; return 0; }
  for p in "$APPS_DIR/$name.app" "/Applications/$name.app"; do
    [ -d "$p" ] && { printf '%s' "$p"; return 0; }
  done
  p=$(mdfind "kMDItemFSName == '$name.app'" 2>/dev/null | head -1)
  [ -n "$p" ] && [ -d "$p" ] && { printf '%s' "$p"; return 0; }
  return 1
}

# Engine dauerhaft ablegen, Start-App(s) und Deinstallations-App bauen
install_apps() {   # START-APP-INS-DOCK(0/1) LEISTUNGS-APP(0/1) [LEISTUNGS-APP-INS-DOCK(0/1), Standard wie Start-App]
  local dock=$1 perf=${2:-0} pdock=${3:-$1} icns="" ic_n="" ic_p="" f
  # Vorhandene Apps am Ort belassen, an dem sie liegen – sonst entsteht ein zweites Paar.
  local app un papp
  app=$(find_existing_app "$APP_NAME" "$(state_get STARTER_APP)")   || app="$APPS_DIR/$APP_NAME.app"
  un=$(find_existing_app "$UNINSTALLER_NAME" "$(state_get UNINSTALLER_APP)") || un="$APPS_DIR/$UNINSTALLER_NAME.app"
  papp=$(find_existing_app "$APP_NAME Leistung" "$(state_get PERF_APP)")     || papp="$APPS_DIR/$APP_NAME Leistung.app"
  mkdir -p "$APPS_DIR" "$SUPPORT/app"
  if [ "$HERE" != "$SUPPORT/app/installer" ]; then
    rm -rf "$SUPPORT/app.neu"; mkdir -p "$SUPPORT/app.neu"
    cp -R "$HERE" "$SUPPORT/app.neu/installer" && rm -rf "$SUPPORT/app" && mv "$SUPPORT/app.neu" "$SUPPORT/app" || return 1
  fi
  local WOW; WOW=$(state_get WOW_DIR)
  for f in "$WOW/World of Warcraft.app/Contents/Resources/"*.icns; do [ -f "$f" ] && { icns=$f; break; }; done
  if [ -z "$icns" ] && [ -s "$SUPPORT/wow-icon.png" ]; then icns="$SUPPORT/wow-icon.png"; fi
  if [ -n "$icns" ]; then
    if make_app_icon "$icns" normal "$SUPPORT/icon-start.icns"; then ic_n="$SUPPORT/icon-start.icns"
    elif [ "${icns##*.}" = icns ]; then ic_n=$icns
    else make_icns "$icns" "$SUPPORT/icon-start.icns" && ic_n="$SUPPORT/icon-start.icns"; fi
    if [ "$perf" = 1 ]; then
      if make_app_icon "$icns" leistung "$SUPPORT/icon-leistung.icns"; then ic_p="$SUPPORT/icon-leistung.icns"; else ic_p=$ic_n; fi
    fi
  fi
  log "   Symbole: Quelle ${icns:-keine}, Start-App ${ic_n:-Standard}, Leistungs-App ${ic_p:-–}"
  if [ -e "$app" ] && ! is_our_app "$app" "$STARTER_ID"; then
    log "   Es gibt schon eine fremde App \"$APP_NAME\" – sie wird in den Papierkorb gelegt"; to_trash "$app"
  fi
  build_applet "$SUPPORT/app/installer/apps/starter.applescript" "$app" "$STARTER_ID" "$ic_n" || return 1
  build_applet "$SUPPORT/app/installer/apps/uninstaller.applescript" "$un" "$UNINSTALLER_ID" "" || return 1
  state_set STARTER_APP "$app"; state_set UNINSTALLER_APP "$un"
  if [ "$perf" = 1 ]; then
    if [ -e "$papp" ] && ! is_our_app "$papp" "$STARTER_ID.leistung"; then to_trash "$papp"; fi
    build_applet "$SUPPORT/app/installer/apps/starter.applescript" "$papp" "$STARTER_ID.leistung" "$ic_p" 0.5 || return 1
    state_set PERF_APP "$papp"; log "   Leistungs-App: $papp"
  fi
  [ "$dock" = 1 ] && { dock_add "$app"; state_set DOCK_ADDED 1; }
  [ "$perf" = 1 ] && [ "$pdock" = 1 ] && { dock_add "$papp"; state_set DOCK_ADDED 1; }
  log "   Start-App: $app"; log "   Deinstallation: $un"
}
