#!/bin/bash
# util.sh – kleine Helfer ohne Bezug zu UTM: Prüfsummen, Versionsvergleich, Namen, Dateien, Download.
# Wird von lib/common.sh geladen.

# ---- Prüfsummen ohne Zusatzprogramme ----
sha256_of() {
  local h
  h=$(openssl dgst -sha256 -r "$1" 2>/dev/null | cut -d' ' -f1)
  [ ${#h} -eq 64 ] || h=$(shasum -a 256 "$1" 2>/dev/null | cut -d' ' -f1)
  echo "$h"
}

# ---- Versionsvergleich: ver_ge 5.0.8 5.0.0 ----
ver_ge() {
  local a b i x y
  IFS=. read -r -a a <<< "$1"; IFS=. read -r -a b <<< "$2"
  for i in 0 1 2; do
    x=${a[$i]:-0}; y=${b[$i]:-0}; x=${x%%[!0-9]*}; y=${y%%[!0-9]*}
    [ "${x:-0}" -gt "${y:-0}" ] && return 0
    [ "${x:-0}" -lt "${y:-0}" ] && return 1
  done
  return 0
}

valid_name() { printf '%s' "$1" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,40}$'; }
urlpath()    { printf '%s' "$1" | sed 's/%/%25/g; s/ /%20/g'; }
sed_esc()    { printf '%s' "$1" | sed -e 's/[&|\\]/\\&/g'; }   # Sonderzeichen für den sed-Ersatz schützen

wow_exe() { local n; for n in Wow.exe WoW.exe wow.exe; do [ -f "$1/$n" ] && { echo "$1/$n"; return 0; }; done; return 1; }

check_wow() {   # ORDNER – gibt bei Fehlern einen Text aus und liefert 1
  local d=$1
  [ -d "$d" ] || { echo "Der Ordner wurde nicht gefunden."; return 1; }
  wow_exe "$d" >/dev/null || { echo "Im Ordner fehlt Wow.exe. Bitte den Hauptordner von WoW 3.3.5a wählen."; return 1; }
  [ -d "$d/Data" ] || { echo "Im Ordner fehlt der Unterordner Data. Bitte den Hauptordner von WoW 3.3.5a wählen."; return 1; }
  if [ -n "$(find "$d" -maxdepth 3 -flags +dataless 2>/dev/null | head -1)" ]; then
    echo "Der Ordner liegt in iCloud und ist nicht vollständig auf diesem Mac geladen. Bitte im Finder 'Jetzt laden' wählen oder den Ordner außerhalb von iCloud ablegen."
    return 1
  fi
  return 0
}

fs_type() { mount | awk -v m="$(df "$1" | awk 'NR==2{print $NF}')" '$3==m {gsub(/[(),]/," "); print $4; exit}'; }

to_trash() {   # PFAD – verschiebt in den Papierkorb (wiederherstellbar) statt zu löschen
  local p=$1 b; [ -e "$p" ] || return 0
  b=$(basename "$p"); [ -e "$HOME/.Trash/$b" ] && b="${b%.*} $(date +%H%M%S).${b##*.}"
  mv "$p" "$HOME/.Trash/$b"
}

download_verified() {   # URL DATEI SHA256 BESCHRIFTUNG UNGEFAEHRE_MB – lädt mit Fortschritt, prüft die Prüfsumme
  local url=$1 f=$2 sha=$3 label=$4 mb=${5:-0} i pid sz
  if [ -f "$f" ] && [ "$(sha256_of "$f")" = "$sha" ]; then log "   $label: schon vorhanden und geprüft"; return 0; fi
  for i in 1 2 3; do
    curl -fL --retry 3 --retry-delay 5 -sS -C - -o "$f.part" "$url" &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
      sz=$(( $(stat -f %z "$f.part" 2>/dev/null || echo 0) / 1048576 ))
      if [ "$mb" -gt 0 ]; then detail "$label wird geladen: $sz von ca. $mb MB" $(( sz * 100 / mb > 100 ? 100 : sz * 100 / mb )); else detail "$label wird geladen: $sz MB"; fi
      sleep 2
    done
    wait "$pid"
    if [ -f "$f.part" ] && [ "$(sha256_of "$f.part")" = "$sha" ]; then mv -f "$f.part" "$f"; log "   $label: geladen und Prüfsumme stimmt"; return 0; fi
    log "   $label: Versuch $i fehlgeschlagen (Download oder Prüfsumme)"
    [ -f "$f.part" ] && [ "$(stat -f %z "$f.part")" -ge $(( mb * 1048576 * 9 / 10 )) ] && rm -f "$f.part"
    sleep 5
  done
  return 1
}

# ---- Zeitstempel ISO-8601 (wie "date -Is" in der VM) -> Sekunden seit 1970; leer, wenn unlesbar ----
# date -j -f ist BSD (macOS), date -d ist GNU (Linux) – der Installer und seine Prüfung laufen auf beiden.
iso_to_epoch() {
  local s=$1 t
  t=$(date -j -f '%Y-%m-%dT%H:%M:%S' "$(printf '%s' "$s" | cut -c1-19)" +%s 2>/dev/null) \
    || t=$(date -d "$s" +%s 2>/dev/null) || t=""
  printf '%s' "$t"
}
