#!/bin/bash
# seed.sh – Startdaten der VM (cloud-init): Vorlage guest/user-data.tpl ausfüllen, seed.iso bauen.
# Wird von lib/common.sh geladen.

# render_user_data VORLAGE ZIEL GASTORDNER
# Erwartet die Werte aus detect_locale (LOCALE, TZ_NAME, XKB_L, XKB_V, LANGPACK, WINE_KBD) sowie
# HANGOVER_VERSION, HANGOVER_SHA256, WOWMAC_VERSION und GUEST_UID (Standard: eigene UID).
# Liefert 1, wenn ein Platzhalter übrig bleibt oder eine Gastdatei fehlt.
render_user_data() {
  local tpl=$1 out=$2 gdir=$3 bf
  bf=$(mktemp "${TMPDIR:-/tmp}/wowmac-wf.XXXXXX") || return 1
  render_guest_write_files "$gdir" > "$bf" || { rm -f "$bf"; return 1; }
  awk -v user=wow -v uid="${GUEST_UID:-$(id -u)}" -v loc="$LOCALE" -v tz="$TZ_NAME" -v xl="$XKB_L" -v xv="$XKB_V" \
      -v lp="$LANGPACK" -v wk="$WINE_KBD" -v hv="$HANGOVER_VERSION" -v hs="$HANGOVER_SHA256" -v wv="$WOWMAC_VERSION" \
      -v bf="$bf" '
    $0 == "__LANGPACK__" { if (lp != "") print lp; next }
    $0 == "__GUEST_WRITE_FILES__" { while ((getline l < bf) > 0) print l; close(bf); next }
    { gsub(/__USER__/, user); gsub(/__UID__/, uid); gsub(/__LOCALE__/, loc); gsub(/__TZ__/, tz)
      gsub(/__XKB_LAYOUT__/, xl); gsub(/__XKB_VARIANT__/, "\"" xv "\""); gsub(/__WINE_KBD__/, wk)
      gsub(/__HANGOVER_VERSION__/, hv); gsub(/__HANGOVER_SHA256__/, hs); gsub(/__WOWMAC_VERSION__/, wv); print }' \
    "$tpl" > "$out" || { rm -f "$bf"; return 1; }
  rm -f "$bf"
  if grep -q "__[A-Z_]*__" "$out"; then grep -n "__[A-Z_]*__" "$out" | head -3; return 1; fi
  return 0
}

# make_seed_iso ORDNER ZIEL.iso – ISO mit user-data und meta-data (Volume "cidata")
make_seed_iso() {
  rm -f "$2"
  hdiutil makehybrid -o "$2" "$1" -iso -joliet -default-volume-name cidata >/dev/null
}
