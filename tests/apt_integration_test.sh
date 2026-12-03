#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Ciclo de vida de extremo a extremo de tlania-archive-keyring + tlania-release en un sistema Debian 13.
# Se ejecuta como root en un contenedor debian:13 desechable (.github/ci/asroot), nunca en un
# sistema real: instala, actualiza, elimina y purga paquetes.
#
# Archivo local: los repositorios se construyen con apt-ftparchive y se firman con una llave desechable
# generada aquí; los paquetes construidos se reempaquetan con solo dos cambios (el archivo del llavero
# contiene el certificado desechable, los URIs apuntan al repositorio local), de modo que el ciclo de vida
# de dpkg/ucf es el de los paquetes reales. La llave de lanzamiento real se verifica con
# deb_test.sh (huella) y contra un fixture firmado fuera de CI.
# Uso: apt_integration_test.sh [directorio-con-debs]   (predeterminado: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=$(cd "${1:-$here/../ci-out}" && pwd)
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
[ "$(id -u)" = 0 ] || { echo "FAIL: run as root in a throwaway debian:13 container"; exit 1; }
# un contenedor desechable, o el constructor QEMU desde cero ya revertido (lab/run-from-zero-qemu.sh crea la marca)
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

# _apt debe poder leer los repositorios locales: un directorio temporal legible por todos, que se elimina al salir
work=$(mktemp -d /var/tmp/tlania-apt-test.XXXXXX); chmod 755 "$work"
cleanup() {
    dpkg --purge tlania tlania-release tlania-archive-keyring >/dev/null 2>&1
    rm -f /etc/apt/sources.list.d/tlania-fixture-forky.sources
    gpgconf --homedir "$work/gnupg" --kill all >/dev/null 2>&1
    rm -rf "$work"
}
trap cleanup EXIT
# el ejecutor de CI instala primero todos los paquetes construidos: se parte de un sistema sin ellos
dpkg --purge tlania tlania-release tlania-branding tlania-archive-keyring >/dev/null 2>&1
rm -f /etc/apt/sources.list.d/tlania.sources*

# --- llave de firma desechable (nunca la llave de lanzamiento)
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
    # generado fuera del árbol: apt-ftparchive calcularía el hash de un Release que ya estuviera en él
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
# la siguiente versión de Debian (forky) vista por apt, con una versión superior del mismo nombre
fix tlania-fixture 2.0 "$work/forky/pool/forky"
repo "$work/forky" forky Debian Debian

# --- repack <deb> <salida> <versión>: llavero de prueba y URIs locales, nada más cambia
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
# la siguiente versión incluye un tlania.sources distinto (una actualización que cambia el archivo)
d=$(mktemp -d "$work/next.XXXX"); dpkg-deb -R "$work/release-next.deb" "$d"
echo '# changed by the next version' >> "$d/usr/share/tlania-release/tlania.sources"
(cd "$d" && find . -path ./DEBIAN -prune -o -type f -print | sed 's#^\./##' | sort | xargs md5sum > DEBIAN/md5sums)
dpkg-deb -b --root-owner-group "$d" "$work/release-next.deb" >/dev/null

# update_ok <etiqueta>: apt-get update termina con 0 y no imprime ninguna línea W:/E:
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

# --- preferencias: o=Tlania 600, n=forky -1 (suite de fixture agregada con su propio Signed-By)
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

# --- vendor de dpkg
[ "$(dpkg-vendor --vendor tlania --query Parent 2>/dev/null)" = Debian ] && ok "dpkg-vendor --vendor tlania: Parent Debian" \
    || bad "dpkg-vendor Parent: $(dpkg-vendor --vendor tlania --query Parent 2>&1)"
[ "$(dpkg-vendor --query Vendor 2>/dev/null)" = Debian ] && ok "dpkg-vendor --query Vendor still Debian" \
    || bad "dpkg-vendor Vendor: $(dpkg-vendor --query Vendor 2>&1)"
for f in /etc/os-release /etc/debian_version /etc/issue /etc/motd /etc/dpkg/origins/default; do
    [ -z "$(dpkg -S "$f" 2>/dev/null | grep -i tlania)" ] && ok "$f not owned by a Tlania package" || bad "$f owned by Tlania"
done
[ -z "$(dpkg-divert --list | grep -i tlania)" ] && ok "no diversion by a Tlania package" || bad "Tlania diversions"

# --- reinstalar la misma versión no cambia nada
before=$(md5sum "$SRC" "$PIN" "$ORIG" /etc/tlania-release)
out=$(apt-get install -y --reinstall "$work/release.deb" 2>&1 </dev/null) && ok "re-install exit 0" || { bad "re-install"; tail -5 <<<"$out"; }
[ "$(md5sum "$SRC" "$PIN" "$ORIG" /etc/tlania-release)" = "$before" ] && ok "re-install: files unchanged" || bad "re-install changed files"
compgen -G '/etc/apt/sources.list.d/tlania.sources.*' >/dev/null && bad "re-install left a ucf/dpkg side file" || ok "re-install: no side file"

# --- el cambio de canal (lo que hace el ayudante de cambio de canal) sobrevive a una actualización que cambia el archivo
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
# de vuelta al canal entregado para el resto de la prueba
cp "$work/sources.before" "$SRC"

# --- remove conserva la configuración, purge la elimina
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
