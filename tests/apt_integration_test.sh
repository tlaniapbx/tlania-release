#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# End-to-end life cycle of tlania-archive-keyring + tlania-release on a Debian 13 system
# (T16.1). Runs as root in a throwaway debian:13 container (.github/ci/asroot), never on a
# real system: it installs, upgrades, removes and purges packages.
#
# Local file: repositories are built with apt-ftparchive and signed with a throwaway key
# generated here; the built packages are repacked with only two changes (the keyring file
# holds the throwaway certificate, the URIs point at the local repository), so the dpkg/ucf
# life cycle is the one of the real packages. The real release key is checked by
# deb_test.sh (fingerprint) and against a signed fixture outside CI.
# Usage: apt_integration_test.sh [dir-with-debs]   (default: ci-out/)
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
for t in apt-ftparchive gpg dpkg-vendor; do
    command -v $t >/dev/null || { echo "FAIL: $t missing (.github/ci/deps: apt-utils gnupg; dpkg-dev)"; exit 1; }
done
pick() { ls "$dir"/"$1"_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1; }
rel=$(pick tlania-release); key=$(pick tlania-archive-keyring)
[ -f "$rel" ] && [ -f "$key" ] || { echo "FAIL: tlania-release/tlania-archive-keyring .deb not in $dir"; exit 1; }
SRC=/etc/apt/sources.list.d/tlania.sources
PIN=/etc/apt/preferences.d/tlania
ORIG=/etc/dpkg/origins/tlania
KEYRING=/usr/share/keyrings/tlania-archive-keyring.pgp

# _apt must read the local repositories: a world-readable scratch directory, removed at exit
work=$(mktemp -d /var/tmp/tlania-apt-test.XXXXXX); chmod 755 "$work"
cleanup() {
    dpkg --purge tlania tlania-release tlania-archive-keyring >/dev/null 2>&1
    rm -f /etc/apt/sources.list.d/tlania-fixture-forky.sources
    gpgconf --homedir "$work/gnupg" --kill all >/dev/null 2>&1
    rm -rf "$work"
}
trap cleanup EXIT
# the CI runner installs every built package first: start from a system without them
dpkg --purge tlania tlania-release tlania-branding tlania-archive-keyring >/dev/null 2>&1
rm -f /etc/apt/sources.list.d/tlania.sources*

# --- throwaway signing key (never the release key)
export GNUPGHOME=$work/gnupg; mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase '' --quick-gen-key 'Tlania test key (throwaway) <test@invalid>' ed25519 sign 1d 2>/dev/null \
    || { echo "FAIL: cannot generate the throwaway key"; exit 1; }
gpg --batch --export > "$work/test-keyring.pgp"

# --- a tiny native fixture package: fix <name> <version> <outdir>
fix() {
    local d=$work/pkg-$1-$2
    mkdir -p "$d/DEBIAN" "$d/usr/share/doc/$1"
    printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: Tlania test <test@invalid>\nDescription: fixture\n fixture\n' \
        "$1" "$2" > "$d/DEBIAN/control"
    echo fixture > "$d/usr/share/doc/$1/README"
    mkdir -p "$3"; dpkg-deb -b --root-owner-group "$d" "$3/${1}_${2}_all.deb" >/dev/null
}
# repo <root> <suite> <origin> <label>: flat pool + dists/<suite>/main/binary-amd64, signed
repo() {
    local root=$1 suite=$2 bin=$1/dists/$2/main/binary-amd64
    mkdir -p "$bin"
    (cd "$root" && apt-ftparchive packages "pool/$suite" > "dists/$suite/main/binary-amd64/Packages")
    gzip -9nk "$bin/Packages"
    # generated outside the tree: apt-ftparchive would hash a Release already in it
    apt-ftparchive -o APT::FTPArchive::Release::Origin="$3" -o APT::FTPArchive::Release::Label="$4" \
        -o APT::FTPArchive::Release::Suite="$suite" -o APT::FTPArchive::Release::Codename="$suite" \
        -o APT::FTPArchive::Release::Architectures=amd64 -o APT::FTPArchive::Release::Components=main \
        release "$root/dists/$suite" > "$work/Release.tmp"
    mv "$work/Release.tmp" "$root/dists/$suite/Release"
    gpg --batch --yes --digest-algo SHA512 --clearsign -o "$root/dists/$suite/InRelease" "$root/dists/$suite/Release"
    gpg --batch --yes --digest-algo SHA512 --armor --detach-sign -o "$root/dists/$suite/Release.gpg" "$root/dists/$suite/Release"
}
fix tlania-fixture 1.0 "$work/tlania/pool/tlania-13-testing"
repo "$work/tlania" tlania-13-testing Tlania Tlania
# the next Debian release (forky) as seen by apt, with a higher version of the same name
fix tlania-fixture 2.0 "$work/forky/pool/forky"
repo "$work/forky" forky Debian Debian

# --- repack <deb> <out> <version>: test keyring and local URIs, nothing else changes
repack() {
    local d; d=$(mktemp -d "$work/repack.XXXX")
    dpkg-deb -R "$1" "$d"
    sed -i "s/^Version: .*/Version: $3/" "$d/DEBIAN/control"
    [ -f "$d$KEYRING" ] && cp "$work/test-keyring.pgp" "$d$KEYRING"
    [ -f "$d/usr/share/tlania-release/tlania.sources" ] && \
        sed -i "s#^URIs: .*#URIs: file:$work/tlania#" "$d/usr/share/tlania-release/tlania.sources"
    (cd "$d" && find . -path ./DEBIAN -prune -o -type f -print | sed 's#^\./##' | sort | xargs md5sum > DEBIAN/md5sums)
    dpkg-deb -b --root-owner-group "$d" "$2" >/dev/null
}
v=$(dpkg-deb -f "$rel" Version)
repack "$key" "$work/keyring.deb" "$v"
repack "$rel" "$work/release.deb" "$v"
repack "$rel" "$work/release-next.deb" "${v}+next1"
# the next version ships a different tlania.sources (an upgrade that changes the file)
d=$(mktemp -d "$work/next.XXXX"); dpkg-deb -R "$work/release-next.deb" "$d"
echo '# changed by the next version' >> "$d/usr/share/tlania-release/tlania.sources"
(cd "$d" && find . -path ./DEBIAN -prune -o -type f -print | sed 's#^\./##' | sort | xargs md5sum > DEBIAN/md5sums)
dpkg-deb -b --root-owner-group "$d" "$work/release-next.deb" >/dev/null

# update_ok <label>: apt-get update exits 0 and prints no W:/E: line
update_ok() {
    local out; out=$(apt-get update 2>&1 </dev/null); local rc=$?
    if [ $rc = 0 ] && ! grep -qE '^(W|E|Err):' <<<"$out"; then ok "$1: apt-get update exit 0, no warning"
    else bad "$1: apt-get update rc=$rc"; grep -E '^(W|E|Err):' <<<"$out" | head -5; fi
    LAST_UPDATE=$out
}

# --- install
out=$(apt-get install -y "$work/keyring.deb" "$work/release.deb" 2>&1 </dev/null) \
    && ok "install tlania-archive-keyring + tlania-release" || { bad "install failed"; tail -5 <<<"$out"; }
[ -f "$SRC" ] && [ -f "$PIN" ] && [ -f "$ORIG" ] && ok "sources, pin and origins in place" || bad "files missing after install"
grep -q "^URIs: file:$work/tlania$" "$SRC" && ok "tlania.sources placed from the package template" || bad "tlania.sources content"
update_ok "installed"
grep -q "file:$work/tlania tlania-13-testing InRelease" <<<"$LAST_UPDATE" && ok "testing suite fetched (signed InRelease)" \
    || bad "testing suite not fetched"
grep -q ' tlania-13 ' <<<"$LAST_UPDATE" && bad "disabled tlania-13 stanza was fetched" || ok "tlania-13 stanza stays disabled"

# --- pins: o=Tlania 600, n=forky -1 (fixture suite added with its own Signed-By)
cat > /etc/apt/sources.list.d/tlania-fixture-forky.sources <<EOF
Types: deb
URIs: file:$work/forky
Suites: forky
Components: main
Signed-By: $work/test-keyring.pgp
EOF
update_ok "with the forky fixture"
pol=$(apt-cache policy 2>/dev/null)
prio() { awk -v m="$1" '/^ *-?[0-9]+ /{p=$1} index($0, m) {print p; exit}' <<<"$pol"; }
[ "$(prio 'o=Tlania,')" = 600 ] && ok "apt-cache policy: o=Tlania at 600" || bad "o=Tlania priority: $(prio 'o=Tlania,')"
[ "$(prio 'n=forky,')" = -1 ] && ok "apt-cache policy: n=forky at -1" || bad "n=forky priority: $(prio 'n=forky,')"
cand=$(apt-cache policy tlania-fixture | awk '/Candidate:/{print $2}')
[ "$cand" = 1.0 ] && ok "candidate comes from Tlania, never from forky (1.0 over 2.0)" || bad "candidate: $cand"
rm -f /etc/apt/sources.list.d/tlania-fixture-forky.sources

# --- dpkg vendor (D23)
[ "$(dpkg-vendor --vendor tlania --query Parent 2>/dev/null)" = Debian ] && ok "dpkg-vendor --vendor tlania: Parent Debian" \
    || bad "dpkg-vendor Parent: $(dpkg-vendor --vendor tlania --query Parent 2>&1)"
[ "$(dpkg-vendor --query Vendor 2>/dev/null)" = Debian ] && ok "dpkg-vendor --query Vendor still Debian" \
    || bad "dpkg-vendor Vendor: $(dpkg-vendor --query Vendor 2>&1)"
for f in /etc/os-release /etc/debian_version /etc/issue /etc/motd /etc/dpkg/origins/default; do
    [ -z "$(dpkg -S "$f" 2>/dev/null | grep -i tlania)" ] && ok "$f not owned by a Tlania package" || bad "$f owned by Tlania"
done
[ -z "$(dpkg-divert --list | grep -i tlania)" ] && ok "no diversion by a Tlania package" || bad "Tlania diversions"

# --- re-install of the same version changes nothing
before=$(md5sum "$SRC" "$PIN" "$ORIG" /etc/tlania-release)
out=$(apt-get install -y --reinstall "$work/release.deb" 2>&1 </dev/null) && ok "re-install exit 0" || { bad "re-install"; tail -5 <<<"$out"; }
[ "$(md5sum "$SRC" "$PIN" "$ORIG" /etc/tlania-release)" = "$before" ] && ok "re-install: files unchanged" || bad "re-install changed files"
compgen -G '/etc/apt/sources.list.d/tlania.sources.*' >/dev/null && bad "re-install left a ucf/dpkg side file" || ok "re-install: no side file"

# --- channel switch (what the T14.2 helper does) survives an upgrade that changes the file
cp "$SRC" "$work/sources.before"
sed -i -e '/^Suites: tlania-13-testing$/,/^Enabled:/ s/^Enabled: yes/Enabled: no/' \
       -e '/^Suites: tlania-13$/,/^Enabled:/ s/^Enabled: no/Enabled: yes/' "$SRC"
switched=$(grep '^Enabled:' "$SRC" | xargs)
[ "$switched" = "Enabled: no Enabled: yes Enabled: no" ] && ok "local switch to the stable stanza" || bad "switch: $switched"
out=$(apt-get install -y "$work/release-next.deb" 2>&1 </dev/null); rc=$?
[ $rc = 0 ] && ok "upgrade with a changed tlania.sources: exit 0, stdin closed" || { bad "upgrade rc=$rc"; tail -8 <<<"$out"; }
grep -qiE 'conffile prompt|What would you like to do' <<<"$out" && bad "upgrade asked about tlania.sources" || ok "upgrade asked nothing"
[ "$(dpkg-query -W -f='${Version}' tlania-release)" = "${v}+next1" ] && ok "tlania-release upgraded" || bad "not upgraded"
[ "$(grep '^Enabled:' "$SRC" | xargs)" = "$switched" ] && ok "upgrade kept the administrator's Enabled: values" \
    || bad "upgrade lost the switch: $(grep '^Enabled:' "$SRC" | xargs)"
# back to the shipped channel for the rest of the test
cp "$work/sources.before" "$SRC"

# --- remove keeps the configuration, purge deletes it
apt-get remove -y tlania-release >/dev/null 2>&1 </dev/null && ok "remove exit 0" || bad "remove"
[ -f "$SRC" ] && [ -f "$PIN" ] && ok "remove: tlania.sources and the pin stay" || bad "remove deleted configuration"
update_ok "after remove"
apt-get purge -y tlania-release >/dev/null 2>&1 </dev/null && ok "purge exit 0" || bad "purge"
[ ! -e "$SRC" ] && [ ! -e "$PIN" ] && [ ! -e "$ORIG" ] && [ ! -e /etc/tlania-release ] && ok "purge: Tlania files gone" \
    || bad "purge left: $(for f in "$SRC" "$PIN" "$ORIG" /etc/tlania-release; do [ -e "$f" ] && echo "$f"; done | xargs)"
left=$(compgen -G '/etc/apt/sources.list.d/*tlania*' | xargs)
[ -n "$left" ] && bad "purge left $left" \
    || ok "purge: nothing Tlania left in sources.list.d"
update_ok "after purge"
grep -q tlania <<<"$LAST_UPDATE" && bad "apt still reads a Tlania source" || ok "after purge only the Debian sources are read"
[ -f "$KEYRING" ] && ok "keyring stays installed with its own package" || bad "keyring gone with tlania-release"

echo "apt_integration_test: $pass passed, $fail failed"
[ "$fail" = 0 ]
