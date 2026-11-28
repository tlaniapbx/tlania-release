#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Effect of the needrestart policy of tlania-release (T16.4, D46) on a system with systemd as
# PID 1: after a noninteractive package operation, a service running a replaced binary is
# restarted automatically, asterisk.service is not, and nothing waits for an answer.
# Not run by .github/ci/deb13.sh (its container has no systemd). Run it as root inside a
# throwaway tlania/base:deb13 container with the built packages copied to a directory that
# is not a tmpfs (the base container mounts /tmp as tmpfs):
#   sudo docker run -d --name tl13-nr --cgroupns host --tmpfs /run --tmpfs /run/lock --tmpfs /tmp \
#       -v /sys/fs/cgroup:/sys/fs/cgroup:rw --stop-signal SIGRTMIN+3 -v "$PWD":/src:ro tlania/base:deb13
#   sudo docker exec tl13-nr bash -c 'cp -r /src /root/src && cd /root/src && bash tests/systemd/needrestart_effect.sh ci-out'
# Usage: needrestart_effect.sh [dir-with-debs]   (default: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
dir=$(cd "${1:-$here/ci-out}" && pwd)
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
[ "$(id -u)" = 0 ] || { echo "FAIL: run as root"; exit 1; }
[ "$(ps -o comm= -p 1)" = systemd ] || { echo "FAIL: systemd is not PID 1"; exit 1; }
# a throwaway container, or the reverted QEMU from-zero builder (lab/run-from-zero-qemu.sh marks it)
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ -f /run/tlania-throwaway-builder ] ||
    { echo "FAIL: refusing to run outside a throwaway container or builder"; exit 1; }
export DEBIAN_FRONTEND=noninteractive
pick() { ls "$dir"/"$1"_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1; }
rel=$(pick tlania-release); key=$(pick tlania-archive-keyring); brand=$(pick tlania-branding)
[ -f "$rel" ] && [ -f "$key" ] && [ -f "$brand" ] || { echo "FAIL: built .deb packages not in $dir"; exit 1; }
command -v needrestart >/dev/null || { apt-get -qq update && apt-get -y -qq install needrestart >/dev/null </dev/null; } \
    || { echo "FAIL: needrestart not installable"; exit 1; }
apt-get install -y "$key" "$rel" >/dev/null 2>&1 </dev/null && ok "install tlania-release" || { bad "install"; exit 1; }

# two stub services running their own copy of sleep
lib=/usr/local/lib/tlania-nr-test; mkdir -p "$lib"
for s in asterisk tlania-stub; do
    cp /usr/bin/sleep "$lib/$s"
    printf '[Unit]\nDescription=needrestart test stub %s\n[Service]\nExecStart=%s infinity\n' "$s" "$lib/$s" \
        > "/etc/systemd/system/$s.service"
done
systemctl daemon-reload
systemctl start asterisk.service tlania-stub.service
ts() { systemctl show -p ActiveEnterTimestampMonotonic --value "$1"; }
a0=$(ts asterisk.service); s0=$(ts tlania-stub.service)
[ "$(systemctl is-active asterisk.service tlania-stub.service | xargs)" = "active active" ] && ok "stubs running" || bad "stubs not running"
# replace the binaries under the running processes (new inode, as a package upgrade does)
sleep 1
for s in asterisk tlania-stub; do cp /usr/bin/sleep "$lib/$s.new"; mv -f "$lib/$s.new" "$lib/$s"; done
needrestart -b -r l 2>/dev/null | grep -q 'NEEDRESTART-SVC: tlania-stub.service' && ok "needrestart sees the outdated stub" \
    || bad "needrestart does not see the outdated stub"

# any noninteractive package operation runs needrestart through its apt hook
out=$(timeout 300 apt-get install --reinstall -y "$brand" 2>&1 </dev/null); rc=$?
[ $rc = 0 ] && ok "apt-get install --reinstall exit 0 with stdin closed (no prompt blocked)" || { bad "reinstall rc=$rc"; tail -5 <<<"$out"; }
sleep 2
[ "$(ts tlania-stub.service)" != "$s0" ] && ok "tlania-stub.service restarted automatically" || bad "tlania-stub.service not restarted"
[ "$(ts asterisk.service)" = "$a0" ] && ok "asterisk.service not restarted" || bad "asterisk.service was restarted"
[ "$(systemctl is-active asterisk.service)" = active ] && ok "asterisk.service still active" || bad "asterisk.service not active"
needrestart -b -r l 2>/dev/null | grep -q 'NEEDRESTART-SVC: asterisk.service' && ok "asterisk.service still listed as pending restart" \
    || bad "asterisk.service not listed as pending"

systemctl stop asterisk.service tlania-stub.service
rm -f /etc/systemd/system/asterisk.service /etc/systemd/system/tlania-stub.service; rm -rf "$lib"
systemctl daemon-reload
echo "needrestart_effect: $pass passed, $fail failed"
[ "$fail" = 0 ]
