#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Update policy of an installed Tlania system (T16.4, D26, D46): the drop-ins of tlania-release
# for unattended-upgrades and needrestart, read by the real tools of Debian 13.
# Runs as root in a throwaway debian:13 container (.github/ci/asroot) with unattended-upgrades
# and needrestart installed (.github/ci/deps): it installs, removes and purges tlania-release.
# Usage: update_policy_test.sh [dir-with-debs]   (default: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=$(cd "${1:-$here/../ci-out}" && pwd)
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
[ "$(id -u)" = 0 ] || { echo "FAIL: run as root in a throwaway debian:13 container"; exit 1; }
# a throwaway container, or the reverted QEMU from-zero builder (lab/run-from-zero-qemu.sh marks it)
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ -f /run/tlania-throwaway-builder ] ||
    { echo "FAIL: refusing to run outside a throwaway container or builder"; exit 1; }
export DEBIAN_FRONTEND=noninteractive
for t in unattended-upgrade needrestart apt-config perl python3; do
    command -v $t >/dev/null || { echo "FAIL: $t missing (.github/ci/deps: unattended-upgrades needrestart)"; exit 1; }
done
pick() { ls "$dir"/"$1"_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1; }
rel=$(pick tlania-release); key=$(pick tlania-archive-keyring)
[ -f "$rel" ] && [ -f "$key" ] || { echo "FAIL: tlania-release/tlania-archive-keyring .deb not in $dir"; exit 1; }
UU=/etc/apt/apt.conf.d/52tlania-unattended-upgrades
NR=/etc/needrestart/conf.d/50-tlania.conf
DAHDI=/etc/apt/apt.conf.d/53tlania-dahdi-kernel
LC=/etc/apt/listchanges.conf.d/tlania.conf
# apt-listchanges (tasksel standard on the ISO) is installed here when the image lacks it
lc_installed=
cleanup() {
    rm -f "$DAHDI"
    dpkg --purge tlania tlania-release >/dev/null 2>&1
    [ -z "$lc_installed" ] || apt-get purge -y apt-listchanges >/dev/null 2>&1 </dev/null
    [ -z "${stub:-}" ] || rm -rf "$stub"
}
trap cleanup EXIT
dpkg --purge tlania tlania-release >/dev/null 2>&1
# the Tlania source points at the published repository: the dry runs below read only the
# Debian lists, so it is not fetched here (apt_integration_test.sh covers the source)
if ! dpkg-query -W -f '${Status}' apt-listchanges 2>/dev/null | grep -q 'install ok installed'; then
    apt-get install -y apt-listchanges >/dev/null 2>&1 </dev/null && lc_installed=1 \
        || { echo "FAIL: cannot install apt-listchanges"; exit 1; }
fi
apt-get install -y "$key" "$rel" >/dev/null 2>&1 </dev/null && ok "install tlania-release" || { bad "install"; exit 1; }

pat() { apt-config dump | grep '^Unattended-Upgrade::Origins-Pattern:: '; }
dump=$(apt-config dump 2>&1) && ok "apt-config dump exit 0" || bad "apt-config dump failed"
[ "$(pat | wc -l)" = 1 ] && ok "one Origins-Pattern entry" || bad "Origins-Pattern entries: $(pat | wc -l)"
pat | grep -qF '"origin=Debian,codename=${distro_codename}-security,label=Debian-Security";' \
    && ok "the entry is Debian security" || bad "pattern: $(pat)"
pat | grep -qi tlania && bad "a Tlania origin is upgraded unattended" || ok "no Tlania origin"
pat | grep -q 'label=Debian";' && bad "plain label=Debian pattern present" || ok "no plain label=Debian pattern"
grep -qx 'Unattended-Upgrade::Automatic-Reboot "false";' <<<"$dump" && ok "Automatic-Reboot false" || bad "Automatic-Reboot"
grep -qx 'APT::Periodic::Unattended-Upgrade "1";' <<<"$dump" && ok "APT::Periodic::Unattended-Upgrade 1" || bad "Periodic"
bl() { apt-config dump | grep -c '^Unattended-Upgrade::Package-Blacklist:: '; }
[ "$(bl)" = 0 ] && ok "without DAHDI: no kernel blacklist" || bad "without DAHDI: $(bl) blacklist entries"

# the dry run of the real tool: allowed origins and blacklist as it reads them
# uurun <log>: unattended-upgrade --dry-run -d, output in <log>
uurun() { unattended-upgrade --dry-run -d > "$1" 2>&1 </dev/null; }
log=$(mktemp); trap 'cleanup; rm -f "$log"' EXIT
uurun "$log" && ok "unattended-upgrade --dry-run exit 0" || { bad "unattended-upgrade --dry-run rc=$?"; tail -5 "$log"; }
allowed=$(grep -m1 'Allowed origins are:' "$log" | sed 's/.*Allowed origins are: //')
[ "$allowed" = "origin=Debian,codename=trixie-security,label=Debian-Security" ] \
    && ok "dry run: only the Debian security origin is allowed" || bad "dry run allowed origins: $allowed"
grep -m1 'Initial blacklist:' "$log" | grep -q 'linux' && bad "dry run: kernel blacklisted without DAHDI" \
    || ok "dry run: empty blacklist without DAHDI"

# the DAHDI snippet (shipped by tlania-dahdi-dkms, fixture here)
install -m 0644 "$here/fixtures/53tlania-dahdi-kernel" "$DAHDI"
[ "$(bl)" = 2 ] && apt-config dump | grep -q 'Package-Blacklist:: "linux-image";' \
    && apt-config dump | grep -q 'Package-Blacklist:: "linux-headers";' \
    && ok "with DAHDI: linux-image and linux-headers blacklisted" || bad "with DAHDI: blacklist $(bl)"
uurun "$log" && ok "dry run with DAHDI exit 0" || bad "dry run with DAHDI"
grep -m1 'Initial blacklist:' "$log" | grep -q 'linux-image linux-headers' \
    && ok "dry run with DAHDI: blacklist linux-image linux-headers" || bad "dry run blacklist: $(grep -m1 'Initial blacklist' "$log")"
[ "$(pat | wc -l)" = 1 ] && ok "with DAHDI: still one Origins-Pattern" || bad "with DAHDI: patterns changed"
rm -f "$DAHDI"

# needrestart: the drop-in parses and is read
perl -c "$NR" >/dev/null 2>&1 && ok "perl -c 50-tlania.conf" || bad "perl -c 50-tlania.conf"
needrestart -b > "$log" 2>&1 </dev/null && ok "needrestart -b exit 0" || { bad "needrestart -b"; tail -3 "$log"; }
cfg=$(perl -e 'our %nrconf; do "/etc/needrestart/needrestart.conf"; die $@ if $@;
    print "$_=$nrconf{$_}\n" for qw(restart kernelhints ucodehints);
    for my $svc (qw(asterisk.service tlania-stub.service)) {
        my @m = grep { $svc =~ $_ } keys %{$nrconf{override_rc}};
        print "$svc=", (@m ? join(",", map { $nrconf{override_rc}->{$_} } @m) : "none"), "\n";
    }' 2>&1)
grep -qx 'restart=a' <<<"$cfg" && ok "needrestart reads restart=a" || bad "needrestart restart: $cfg"
grep -qx 'kernelhints=-1' <<<"$cfg" && ok "needrestart kernel hints non-interactive" || bad "kernelhints: $cfg"
grep -qx 'ucodehints=0' <<<"$cfg" && ok "needrestart microcode prompts off" || bad "ucodehints: $cfg"
grep -qx 'asterisk.service=0' <<<"$cfg" && ok "needrestart: asterisk.service never restarted" || bad "asterisk override: $cfg"
grep -qx 'tlania-stub.service=none' <<<"$cfg" && ok "the asterisk override does not catch other services" || bad "override scope: $cfg"

# FX-113: apt-listchanges reads the drop-in. populate_database is what the hourly
# apt-listchanges.timer of Debian 13 runs; without no_network it calls "apt-get changelog" for
# every package with no local changelog (metadata.ftp-master.debian.org). A stub apt-get first
# in PATH records those calls instead of reaching the network.
stub=$(mktemp -d)
printf '#!/bin/sh\necho "$*" >> "%s/calls"\nexit 1\n' "$stub" > "$stub/apt-get"; chmod 0755 "$stub/apt-get"
# populate: one populate_database run on a fresh seen database; prints the stubbed changelog calls
populate() {
    rm -f "$stub/calls" /var/lib/apt/listchanges /var/lib/apt/listchanges-old
    PATH=$stub:$PATH python3 -m apt_listchanges.populate_database --profile apt >/dev/null 2>&1 </dev/null
    grep -c ' changelog ' "$stub/calls" 2>/dev/null || echo 0
}
[ -f "$LC" ] && ok "$LC installed" || bad "$LC missing"
n=$(populate)
[ "$n" = 0 ] && ok "apt-listchanges populate_database: no apt-get changelog with the drop-in" \
    || bad "apt-listchanges populate_database ran apt-get changelog $n times with the drop-in"

# remove keeps the drop-ins (conffiles), purge returns the stock behaviour
apt-get remove -y tlania-release >/dev/null 2>&1 </dev/null
[ -f "$UU" ] && [ -f "$NR" ] && [ "$(pat | wc -l)" = 1 ] && ok "remove keeps the policy" || bad "remove dropped the policy"
apt-get purge -y tlania-release >/dev/null 2>&1 </dev/null
[ ! -e "$UU" ] && [ ! -e "$NR" ] && [ ! -e "$LC" ] && ok "purge deletes the drop-ins" || bad "purge left drop-ins"
# control: without the drop-in the same run does reach for the network changelogs
n=$(populate)
[ "$n" -gt 0 ] && ok "control: without the drop-in populate_database runs apt-get changelog ($n)" \
    || bad "control: populate_database ran no apt-get changelog without the drop-in (check not meaningful)"
rm -f /var/lib/apt/listchanges /var/lib/apt/listchanges-old
pat | grep -q 'label=Debian";' && [ "$(pat | wc -l)" -gt 1 ] && ok "after purge the stock origins return" \
    || bad "after purge: $(pat | xargs)"

echo "update_policy_test: $pass passed, $fail failed"
[ "$fail" = 0 ]
