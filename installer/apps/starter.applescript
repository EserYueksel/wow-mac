-- __APPNAME__ – Starter (WoW-Mac)
-- Erster Klick: startet nur die Linux-VM "__VMNAME__" in UTM. WoW startet der Spieler dann selbst in der VM
-- über eines der Symbole auf dem Linux-Desktop („World of Warcraft“ bzw. „World of Warcraft (Leistung)“) –
-- so kann das UTM-Fenster vorher auf die gewünschte Größe gezogen oder mit ctrl-cmd-F ins Vollbild geschaltet
-- werden; WoW übernimmt die Auflösung beim Start, wow-resize zieht sie später nach.
-- Weiterer Klick, während die VM läuft: fragt, ob (noch) ein WoW gestartet werden soll – der Weg zur zweiten
-- Instanz, wenn das erste WoW den Linux-Desktop samt Symbolen verdeckt. Nie ohne diese Frage, und kein
-- automatisches Vollbild (der Selbsttest in lib/cmd-status.sh nagelt beides fest).
property vmName : "__VMNAME__"
property launchScale : "__SCALE__" -- "1" = normal, "0.5" = Leistungsmodus (halbe Auflösung, hochskaliert)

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
	set vmStatus to ""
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

	-- Läuft die VM schon? (Der Vergleich mit UTMs Zustand „started“ braucht UTMs Wörterbuch, daher im tell-Block.)
	set vmRunning to false
	try
		with timeout of 10 seconds
			tell application id "com.utmapp.UTM"
				if vmStatus is started then set vmRunning to true
			end tell
		end timeout
	end try
	if vmRunning then
		my offerWow()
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
	-- Fertig: die VM fährt hoch. WoW startet der Spieler in der VM selbst.
end run

-- Die VM läuft schon: nachfragen, ob ein (weiteres) WoW gestartet werden soll. Startet nie ohne Frage.
on offerWow()
	set modeTxt to ""
	if launchScale is not "1" then set modeTxt to " im Leistungsmodus"
	activate
	set btn to button returned of (display dialog "Die VM „" & vmName & "“ läuft bereits." & return & return & ¬
		"„WoW starten“ startet darin ein (weiteres) World of Warcraft" & modeTxt & ". Zwischen mehreren WoW-Fenstern wechselst du mit Wahltaste + Tab." ¬
		buttons {"Abbrechen", "Nur VM zeigen", "WoW starten"} cancel button "Abbrechen" default button 3 with title "__APPNAME__")
	if btn is "WoW starten" then
		try
			with timeout of 30 seconds
				tell application id "com.utmapp.UTM" to execute of virtual machine named vmName at "/usr/local/bin/wow-launch" with arguments {"0", launchScale}
			end timeout
		on error errMsg number errNum
			if errNum is -1743 then
				my noAutomation()
			else
				display alert "WoW konnte nicht gestartet werden" message "Die VM antwortet noch nicht (Gastagent). Bitte ein paar Sekunden warten und erneut versuchen – oder WoW in der VM über das Desktop-Symbol starten." & return & return & errMsg as warning
			end if
			return
		end try
	end if
	tell application id "com.utmapp.UTM" to activate
end offerWow

on noAutomation()
	set btn to button returned of (display dialog "„__APPNAME__“ darf UTM noch nicht steuern." & return & return & "Bitte unter Systemeinstellungen → Datenschutz & Sicherheit → Automation bei „__APPNAME__“ den Schalter für UTM einschalten und die App erneut starten." buttons {"OK", "Einstellungen öffnen"} default button 2 with icon caution)
	if btn is "Einstellungen öffnen" then do shell script "open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Automation'"
end noAutomation
