#!/bin/bash
# Prüft installer/lib/qcow2-grow.sh an einem künstlichen qcow2-v3-Kopf (nur Kopf + leere L1-Tabelle).
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="qcow2-grow"
d=$(t_tmp_home)
IMG="$d/test.qcow2"
if ! command -v python3 >/dev/null; then t_skip "python3 fehlt – kein Testabbild"; return 0; fi

# Kopf: Magic, Version 3, kein Backing-File, cluster_bits 16 (64 KiB), 2 GiB, L1 mit 4 Einträgen bei 0x10000
python3 - "$IMG" <<'PY'
import struct, sys
cluster = 65536
size = 2 * 1024**3
l1_entries = (size + (cluster * cluster // 8) - 1) // (cluster * cluster // 8)   # 4
hdr = struct.pack(">4sIQIIQIIQQIIQQQQII",
    b"QFI\xfb", 3, 0, 0, 16, size, 0, l1_entries, 0x10000, 0x20000, 1, 0, 0x30000,
    0, 0, 0, 4, 104)
img = bytearray(0x30000 + cluster)
img[:len(hdr)] = hdr
open(sys.argv[1], "wb").write(img)
PY
t_ok "Testabbild angelegt" test -s "$IMG"

u() { od -v -An -tx1 -j "$2" -N "$1" "$IMG" | tr -d ' \n'; }
t_eq "0000000080000000" "$(u 8 24)" "vorher: 2 GiB im Kopf"
t_eq "00000004" "$(u 4 36)" "vorher: l1_size 4"

out=$(bash "$ROOT/installer/lib/qcow2-grow.sh" "$IMG" 64 2>&1)
t_match 'qcow2-grow: 2048 MiB -> 65536 MiB' "$out" "wächst auf 64 GiB"
t_eq "0000001000000000" "$(u 8 24)" "nachher: 64 GiB im Kopf"
t_eq "00000080" "$(u 4 36)" "nachher: l1_size 128"

out=$(bash "$ROOT/installer/lib/qcow2-grow.sh" "$IMG" 32 2>&1)
t_match 'nichts zu tun' "$out" "Verkleinern tut nichts"

# Zu groß für die vorhandene L1-Tabelle: 64 KiB Cluster -> 8192 Einträge à 512 MiB = 4 TiB passen, 8 TiB nicht
out=$(bash "$ROOT/installer/lib/qcow2-grow.sh" "$IMG" 8192 2>&1); rc=$?
t_eq 1 "$rc" "zu groß -> Abbruch"
t_match 'L1-Tabelle zu klein' "$out" "... mit klarer Meldung"
t_eq "0000001000000000" "$(u 8 24)" "... und ohne Änderung am Abbild"

printf 'kein qcow2' > "$d/falsch.img"
t_fails "kein qcow2 -> Abbruch" bash "$ROOT/installer/lib/qcow2-grow.sh" "$d/falsch.img" 64
