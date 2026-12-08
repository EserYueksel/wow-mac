#!/bin/bash
# tasten-fix.sh – richtet in der WoW-VM den Tastenwächter ein und schaltet die Xfce-Tastenkürzel ab
# (Alt+Tab bleibt). Für Installationen vor 1.1.1, ohne „Reparieren“. Ändert nichts am Spiel; WoW darf laufen.
# Ab 1.4.0 holt es den Tastenwächter aus dem Repo statt eine Kopie mitzuführen (die driftete sonst auseinander).
# Aufruf: curl -fsSL https://raw.githubusercontent.com/EserYueksel/wow-mac/main/tools/tasten-fix.sh | bash
REPO="${WOWMAC_REPO:-EserYueksel/wow-mac}"
REF="${WOWMAC_REF:-main}"
STATE="$HOME/Library/Application Support/WoW-Mac/state.env"
VM=$( [ -f "$STATE" ] && grep '^VM_NAME=' "$STATE" | tail -1 | cut -d= -f2- )
VM="${1:-${VM:-WoW-Linux}}"
W=$(curl -fsSL "https://raw.githubusercontent.com/$REPO/$REF/installer/guest/wow-tastenwaechter") || { echo "Tastenwächter ließ sich nicht von GitHub laden."; exit 1; }
B64=$(printf '%s\n' "$W" | base64 | tr -d '\n')
read -r -d '' G <<'GAST'
# läuft als root in der VM: Tastenkürzel aus (Alt+Tab bleibt) + Tastenwächter
exec > /tmp/wow-tasten.txt 2>&1
U=wow; [ -f /etc/wow-mac.conf ] && . /etc/wow-mac.conf && U="${WOW_USER:-wow}"
id "$U" >/dev/null || { echo "FEHLER: Benutzer $U fehlt"; exit 1; }
H=$(getent passwd "$U" | cut -d: -f6); X="$H/.config/xfce4/xfconf/xfce-perchannel-xml"
BUS=""
for pid in $(pgrep -u "$U" -x xfconfd) $(pgrep -u "$U" -x xfwm4); do      # Bus der laufenden Sitzung
  BUS=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -1)
  [ -n "$BUS" ] && break
done
if [ -n "$BUS" ] && pgrep -u "$U" -x xfconfd >/dev/null; then
  xq() { sudo -u "$U" -H env DBUS_SESSION_BUS_ADDRESS="$BUS" xfconf-query -c xfce4-keyboard-shortcuts "$@"; }
  echo "Kürzel vorher: $(xq -l | grep -c '/custom/<')"
  for p in xfwm4 commands; do
    xq -p "/$p/custom/override" -n -t bool -s true
    xq -l | grep "^/$p/custom/" | grep -v '/override$' | while IFS= read -r k; do xq -p "$k" -r; done
  done
  xq -p "/xfwm4/custom/<Alt>Tab" -n -t string -s cycle_windows_key
  xq -p "/xfwm4/custom/<Alt><Shift>Tab" -n -t string -s cycle_reverse_windows_key
  echo "Kürzel nachher: $(xq -l | grep -c '/custom/<') (Alt+Tab bleibt)"
else
  mkdir -p "$X"
  cat > "$X/xfce4-keyboard-shortcuts.xml" <<'E'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-keyboard-shortcuts" version="1.0">
  <property name="commands" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
    </property>
  </property>
  <property name="xfwm4" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="&lt;Alt&gt;Tab" type="string" value="cycle_windows_key"/>
      <property name="&lt;Alt&gt;&lt;Shift&gt;Tab" type="string" value="cycle_reverse_windows_key"/>
    </property>
  </property>
</channel>
E
  chown -R "$U:" "$H/.config"
  echo "Keine laufende Sitzung – Datei vorgegeben (gilt ab der nächsten Anmeldung)"
fi
printf '%s' "$1" | base64 -d > /usr/local/sbin/wow-tastenwaechter.neu || { echo "FEHLER: Tastenwächter nicht entpackt"; exit 1; }
chmod 755 /usr/local/sbin/wow-tastenwaechter.neu && mv -f /usr/local/sbin/wow-tastenwaechter.neu /usr/local/sbin/wow-tastenwaechter
cat > /etc/systemd/system/wow-tastenwaechter.service <<'U'
[Unit]
Description=WoW-Mac: haengende Sondertasten nach dem Verlassen der VM loesen

[Service]
ExecStart=/usr/local/sbin/wow-tastenwaechter
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload
systemctl enable wow-tastenwaechter >/dev/null 2>&1
systemctl restart wow-tastenwaechter
sync
sleep 2
echo "Tastenwächter: $(systemctl is-active wow-tastenwaechter)"
journalctl -u wow-tastenwaechter -n 5 --no-pager -o cat
echo FERTIG
GAST
r=$(osascript - "$VM" "$G" "$B64" <<'OSA' 2>&1
on run argv
  tell application id "com.utmapp.UTM"
    set vm to virtual machine named (item 1 of argv)
    if status of vm is not started then return "VM_AUS"
    execute of vm at "/bin/bash" with arguments {"-c", item 2 of argv, "bash", item 3 of argv}
  end tell
  return "ok"
end run
OSA
)
case "$r" in
  VM_AUS) echo "Die VM „${VM}“ läuft nicht. Bitte zuerst die VM über die Start-App öffnen und dann erneut ausführen."; exit 1;;
  ok) ;;
  *) echo "UTM-Fehler: $r"; exit 1;;
esac
sleep 8
osascript - "$VM" <<'OSA'
on run argv
  tell application id "com.utmapp.UTM"
    set f to open file of virtual machine named (item 1 of argv) at "/tmp/wow-tasten.txt" for reading
    return read f
  end tell
end run
OSA
