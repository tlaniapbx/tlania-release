#!/bin/bash
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# The tlania-dahdi .deb: the DAHDI drivers, the Asterisk channel module and the boot-time setup of
# a Tlania system (alpha.3+dahdi). The setup has to succeed on a machine with no DAHDI hardware.
# Usage: dahdi_test.sh [dir-with-debs]   (default: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:-$here/../ci-out}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
deb=$(ls "$dir"/tlania-dahdi_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1)
[ -n "$deb" ] && [ -f "$deb" ] || { echo "FAIL: tlania-dahdi .deb not found in $dir"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
dpkg-deb -x "$deb" "$work/x"; dpkg-deb -e "$deb" "$work/ctl"
field() { dpkg-deb -f "$deb" "$1"; }

[ "$(field Architecture)" = all ] && ok "Architecture: all" || bad "architecture"
dep=$(field Depends)
for p in dahdi-dkms dahdi-linux dahdi linux-headers-amd64 tlania-asterisk-dahdi; do
    grep -qE "(^|, )$p( |,|$)" <<< "$dep" && ok "Depends on $p" || bad "Depends lacks $p ($dep)"
done
for f in usr/lib/modules-load.d/tlania-dahdi.conf usr/lib/systemd/system/tlania-dahdi.service \
         usr/lib/systemd/system/asterisk.service.d/tlania-dahdi.conf usr/libexec/tlania-dahdi-setup \
         usr/share/tlania-dahdi/chan_dahdi.conf; do
    [ -e "$work/x/$f" ] && ok "ships /$f" || bad "missing /$f"
done
[ "$(stat -c %a "$work/x/usr/libexec/tlania-dahdi-setup" 2>/dev/null)" = 755 ] && ok "setup script is executable" || bad "setup script mode"
grep -qx 'dahdi' "$work/x/usr/lib/modules-load.d/tlania-dahdi.conf" 2>/dev/null &&
    grep -qx 'wctdm24xxp' "$work/x/usr/lib/modules-load.d/tlania-dahdi.conf" && ok "modules-load: dahdi, wctdm24xxp" || bad "modules-load content"
u=$work/x/usr/lib/systemd/system/tlania-dahdi.service
grep -q '^Before=asterisk.service' "$u" 2>/dev/null && grep -q '^Type=oneshot' "$u" && grep -q '^RemainAfterExit=yes' "$u" &&
    grep -q '^ExecStart=/usr/libexec/tlania-dahdi-setup' "$u" && ok "unit: oneshot before asterisk, runs the setup" || bad "unit content"
grep -q '^Wants=tlania-dahdi.service' "$work/x/usr/lib/systemd/system/asterisk.service.d/tlania-dahdi.conf" 2>/dev/null &&
    grep -q '^After=tlania-dahdi.service' "$work/x/usr/lib/systemd/system/asterisk.service.d/tlania-dahdi.conf" && ok "asterisk drop-in: after and wants tlania-dahdi" || bad "drop-in content"
grep -q 'enable.*tlania-dahdi' "$work/ctl/postinst" 2>/dev/null && ok "postinst enables the unit" || bad "postinst does not enable the unit"
grep -q 'chan_dahdi.conf' "$work/ctl/postinst" && grep -q '\[ ! -e /etc/asterisk/chan_dahdi.conf \]' "$work/ctl/postinst" &&
    ok "postinst writes chan_dahdi.conf only when absent" || bad "postinst chan_dahdi.conf guard"
# the kernel exclusion: with DAHDI installed, unattended-upgrades leaves kernel packages to the
# administrator (a new kernel needs its DKMS modules built before the reboot)
hold=etc/apt/apt.conf.d/53tlania-dahdi-kernel
[ "$(stat -c %a "$work/x/$hold" 2>/dev/null)" = 644 ] && ok "ships /$hold (0644)" || bad "missing /$hold or wrong mode"
grep -qx "/$hold" "$work/ctl/conffiles" 2>/dev/null && ok "/$hold is a conffile" || bad "/$hold is not a conffile"
bl=$(APT_CONFIG="$work/x/$hold" apt-config dump 2>/dev/null | grep '^Unattended-Upgrade::Package-Blacklist:: ')
[ "$(grep -c . <<< "$bl")" = 2 ] && grep -qx 'Unattended-Upgrade::Package-Blacklist:: "linux-image";' <<< "$bl" &&
    grep -qx 'Unattended-Upgrade::Package-Blacklist:: "linux-headers";' <<< "$bl" &&
    ok "blacklist: linux-image and linux-headers, nothing else" || bad "blacklist entries: $(xargs <<< "$bl")"
# a system that has the first tlania-dahdi (0.1.0~alpha3, no exclusion) must get this one on upgrade
dpkg --compare-versions "$(field Version)" gt '0.1.0~alpha3' && ok "version $(field Version) is newer than 0.1.0~alpha3" ||
    bad "version $(field Version) does not upgrade 0.1.0~alpha3"
# no hardware: every tool is missing or finds nothing, and the setup still exits 0
mkdir -p "$work/empty"
if env -i PATH="$work/empty" /bin/sh "$work/x/usr/libexec/tlania-dahdi-setup" > "$work/setup.out" 2>&1; then
    ok "setup exits 0 with no DAHDI tools and no hardware"
else bad "setup failed without hardware: $(cat "$work/setup.out")"; fi
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
