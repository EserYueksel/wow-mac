-- __APPNAME__ – Starter (WoW-Mac), Fassung 3 vom 01.12.2026
-- Startet nur die Linux-VM "__VMNAME__" in UTM. WoW startet Eser selbst in der VM,
-- über eines der beiden Symbole auf dem Linux-Desktop:
--   „WoW 3.3.5a“            – normale Auflösung
--   „WoW 3.3.5a Leistung“   – kleinere Auflösung, mehr FPS
--
-- Geändert gegenüber Fassung 2:
--   * KEIN automatischer WoW-Start mehr. So kann das Fenster erst auf die gewünschte Größe
--     gezogen (oder mit ctrl-cmd-F ins Vollbild geschaltet) werden; WoW übernimmt die Auflösung
--     beim Start, und wow-resize zieht sie später nach.
--   * Kein automatisches Vollbild (schon in Fassung 2 entfallen).
property vmName : "__VMNAME__"

on run
	try
		tell application id "com.utmapp.UTM" to launch
	on error
		display alert "UTM fehlt" message "UTM wurde nicht gefunden. Bitte den WoW-Mac-Installer erneut ausführen." as critical
		return
	end try

	-- Frisch gestartet kennt UTM seine VMs erst nach ein paar Sekunden: so lange nachfragen (max. 60 s)
	set vmFound to false
	set lastErr to ""
	repeat 60 times
		try
			with timeout of 10 seconds
				tell application id "com.utmapp.UTM" to set vmStatus to status of virtual machine named vmName
			end timeout
			set vmFound to true
			exit repeat
		on error errMsg number errNum
			set lastErr to errMsg
			if errNum is -1743 then
				my noAutomation()
				return
			end if
		end try
		delay 1
	end repeat
	if not vmFound then
		display alert "Die VM konnte nicht gestartet werden" message "Die VM „" & vmName & "“ wurde in UTM nicht gefunden:" & return & lastErr as critical
		return
	end if

	try
		with timeout of 60 seconds
			tell application id "com.utmapp.UTM"
				set vm to virtual machine named vmName
				set vmStatus to status of vm
				if vmStatus is stopped or vmStatus is paused then start vm
				activate
			end tell
		end timeout
	on error errMsg number errNum
		if errNum is -1743 then
			my noAutomation()
		else
			display alert "Die VM konnte nicht gestartet werden" message "Die VM „" & vmName & "“ fehlt in UTM oder startet nicht:" & return & errMsg as critical
		end if
		return
	end try
	-- Fertig: die VM fährt hoch. WoW startet Eser in der VM selbst.
end run

on noAutomation()
	set btn to button returned of (display dialog "„__APPNAME__“ darf UTM noch nicht steuern." & return & return & "Bitte unter Systemeinstellungen → Datenschutz & Sicherheit → Automation bei „__APPNAME__“ den Schalter für UTM einschalten und die App erneut starten." buttons {"OK", "Einstellungen öffnen"} default button 2 with icon caution)
	if btn is "Einstellungen öffnen" then do shell script "open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Automation'"
end noAutomation
