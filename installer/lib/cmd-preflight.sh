#!/bin/bash
# cmd-preflight.sh – "wowmac.sh preflight": Voraussetzungen und Zustand als KEY=WERT (liest die Installer-App).
# Wird von lib/common.sh geladen.

do_preflight() {
  local arm macos major ram cpus free utm ver net vm
  arm=0; [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] && arm=1
  macos=$(sw_vers -productVersion); major=${macos%%.*}
  ram=$(( $(sysctl -n hw.memsize) / 1073741824 ))
  cpus=$(sysctl -n hw.ncpu)
  free=$(df -k "$HOME" | awk 'NR==2{print int($4/1048576)}')
  utm=$(find_utm); ver=""; [ -n "$utm" ] && ver=$(utm_version "$utm")
  net=0; curl -sSfI -m 10 https://github.com >/dev/null 2>&1 && net=1
  vm=$(state_get VM_NAME)
  echo "ARM=$arm"; echo "MACOS=$macos"; echo "MACOS_MAJOR=$major"; echo "RAM_GB=$ram"; echo "CPUS=$cpus"
  echo "FREE_GB=$free"; echo "UTM_APP=$utm"; echo "UTM_VERSION=$ver"
  if [ -z "$utm" ]; then echo "UTM_STATE=missing"; elif ver_ge "$ver" "$UTM_MIN_VERSION"; then echo "UTM_STATE=ok"; else echo "UTM_STATE=old"; fi
  echo "UTM_RUNNING_VMS=$(utm_started_vms)"
  # In UTM nachsehen, statt nur dem Vermerk in state.env zu glauben: wurde früher einmal
  # deinstalliert oder die VM von Hand gebaut, fehlt INSTALL_DONE – der Installer hielt den Mac
  # dann für unbenutzt und legte eine zweite VM an.
  local vmutm="" cand
  for cand in "$vm" "WoW-Linux"; do
    [ -n "$cand" ] || continue
    if vm_exists "$cand"; then vmutm="$cand"; break; fi
  done
  echo "VM_IN_UTM=$vmutm"
  echo "NET=$net"; echo "INSTALLED=$(state_get INSTALL_DONE)"; echo "OUR_VM=$vm"; echo "WOW_DIR=$(state_get WOW_DIR)"
  local rp; rp=$(cat "$SUPPORT/lock/pid" 2>/dev/null); { [ -n "$rp" ] && kill -0 "$rp" 2>/dev/null; } || rp=""
  echo "RUNNING_PID=$rp"
  echo "PREFS_MANUAL=$(state_get UTM_PREFS_MANUAL)"
  echo "APP_NAME=$(state_get APP_NAME)"; echo "UTM_BY_US=$(state_get UTM_INSTALLED_BY_US)"; echo "VERSION=$WOWMAC_VERSION"
  echo "INSTALLED_VERSION=$(state_get INSTALLED_VERSION)"
  local pa; pa=$(state_get PERF_APP); [ -n "$pa" ] && [ -e "$pa" ] || pa=""; echo "PERF_APP=$pa"
}
