#!/bin/bash
# Metadata and payload of the built tlania-release, tlania (meta) and tlania-branding RPMs.
# D1: tlania-release must not take over the OS identity (no system-release/redhat-release
# provides, no os-release file). D9: no Remi on fresh installs (no remi-release requires).
# Usage: rpm_test.sh [dir-with-rpms]   (default: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:-$here/../ci-out}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
pick() { ls "$dir"/"$1"-[0-9]*.noarch.rpm 2>/dev/null | head -1; }
rel=$(pick tlania-release); meta=$(pick tlania); brand=$(pick tlania-branding)
for v in rel meta brand; do
    [ -n "${!v}" ] && [ -f "${!v}" ] || { echo "FAIL: $v RPM not found in $dir"; exit 1; }
done
# The fingerprint pinned here is the Tlania release key (docs/release/key-rotation.md in
# tlania-distro); change it only together with a key rotation.
FPR=A6D248297AB2E6CEE70A5C5E755FC7779BC99E1A
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# --- tlania-release: OS identity untouched (D1)
prov=$(rpm -qp --provides "$rel")
for p in system-release redhat-release almalinux-release base-module; do
    grep -qE "^$p( |\(|$)" <<<"$prov" && bad "tlania-release provides $p" || ok "does not provide $p"
done
files=$(rpm -qlp "$rel")
for f in /etc/os-release /usr/lib/os-release /etc/system-release /etc/redhat-release /etc/almalinux-release \
         /etc/system-release-cpe; do
    grep -qx "$f" <<<"$files" && bad "ships $f" || ok "does not ship $f"
done
req=$(rpm -qp --requires "$rel")
# services of a Tlania system enabled by presets on fresh installs (asterisk.service has no
# enable in its own scriptlets: %systemd_post follows the preset)
grep -qx '/usr/lib/systemd/system-preset/90-tlania.preset' <<<"$files" && ok "ships 90-tlania.preset" || bad "missing 90-tlania.preset"
grep -qx 'epel-release' <<<"$req" && ok "Requires epel-release" || bad "missing Requires epel-release"
grep -q 'remi' <<<"$req" && bad "requires Remi" || ok "no Remi requires (D9)"

pre=$work/preset; mkdir -p "$pre"
(cd "$pre" && rpm2cpio "$rel" | cpio -idm --quiet ./usr/lib/systemd/system-preset/90-tlania.preset) 2>/dev/null
grep -v '^[[:space:]]*#' "$pre/usr/lib/systemd/system-preset/90-tlania.preset" 2>/dev/null | grep -qx 'enable asterisk.service' \
    && ok "90-tlania.preset: enable asterisk.service" || bad "90-tlania.preset does not enable asterisk.service"

# --- tlania-release payload
for f in /etc/tlania-release /etc/yum.repos.d/tlania.repo /etc/pki/rpm-gpg/RPM-GPG-KEY-Tlania \
         /etc/issue.d/tlania.issue /etc/motd.d/tlania /etc/dnf/vars/tlaniarelease; do
    grep -qx "$f" <<<"$files" && ok "ships $f" || bad "missing $f"
done
cfg=$(rpm -qp --configfiles "$rel")
grep -qx /etc/yum.repos.d/tlania.repo <<<"$cfg" && ok "tlania.repo is %config" || bad "tlania.repo not %config"
(cd "$work" && rpm2cpio "$rel" | cpio -idm --quiet) || bad "cannot unpack $rel"
[ "$(cat "$work/etc/tlania-release" 2>/dev/null)" = "Tlania 0.1.0 alpha" ] && ok "/etc/tlania-release = Tlania 0.1.0 alpha" \
    || bad "/etc/tlania-release content: $(cat "$work/etc/tlania-release" 2>/dev/null)"
# console banners name the alpha and are not empty (D20)
grep -q 'Tlania 0.1.0 alpha' "$work/etc/issue.d/tlania.issue" 2>/dev/null && ok "issue names Tlania 0.1.0 alpha" || bad "issue banner"
grep -q 'no apta para producción' "$work/etc/motd.d/tlania" 2>/dev/null && ok "motd says proof of concept, not for production" || bad "motd banner"
[ "$(cat "$work/etc/dnf/vars/tlaniarelease" 2>/dev/null)" = "0.1.0" ] && ok "dnf var tlaniarelease = 0.1.0" \
    || bad "dnf var tlaniarelease"

# ini value: ini <file> <section> <key>
ini() { awk -F= -v s="[$2]" -v k="$3" '/^\[/{in_=($0==s)} in_ && $1==k {sub(/^[^=]*=/,""); print; exit}' "$1"; }
repo=$work/etc/yum.repos.d/tlania.repo
expect() {
    local got; got=$(ini "$repo" "$1" "$2")
    [ "$got" = "$3" ] && ok "[$1] $2=$3" || bad "[$1] $2: expected '$3', got '$got'"
}
expect tlania enabled 0
expect tlania baseurl 'https://tlaniapbx.github.io/tlania-repo/el10/$basearch/'
expect tlania gpgcheck 1
expect tlania repo_gpgcheck 1
expect tlania gpgkey file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Tlania
expect tlania-source enabled 0
expect tlania-source baseurl 'https://tlaniapbx.github.io/tlania-repo/el10/SRPMS/'
expect tlania-testing enabled 1
expect tlania-testing baseurl 'https://tlaniapbx.github.io/tlania-repo/el10/testing/$basearch/'
for s in tlania-source tlania-testing; do
    expect "$s" gpgcheck 1; expect "$s" repo_gpgcheck 1
    expect "$s" gpgkey file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Tlania
done
[ "$(grep -c '^\[' "$repo")" = 3 ] && ok "exactly three repositories" || bad "unexpected repository count"

# --- the public key: only public material, the pinned fingerprint
key=$work/etc/pki/rpm-gpg/RPM-GPG-KEY-Tlania
grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$key" && ok "key is a public key block" || bad "key is not a public key block"
grep -q 'PRIVATE' "$key" && bad "key file contains private material" || ok "no private key material"
if command -v gpg >/dev/null; then
    got=$(gpg --batch --with-colons --show-keys "$key" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
    [ "$got" = "$FPR" ] && ok "key fingerprint $FPR" || bad "key fingerprint: $got"
else
    bad "gpg not installed: fingerprint not checked"
fi

# --- tlania meta package (/bin/sh in the expected list: interpreter of its %pre/%posttrans, provided by bash)
mreq=$(rpm -qp --requires "$meta" | grep -v '^rpmlib(' | awk '{print $1}' | sort -u)
diff <(sort -u "$here/expected-meta-requires.txt") <(printf '%s\n' "$mreq") >/dev/null \
    && ok "tlania Requires = tests/expected-meta-requires.txt" \
    || { bad "tlania Requires differ:"; diff <(sort -u "$here/expected-meta-requires.txt") <(printf '%s\n' "$mreq"); }
grep -q 'remi' <<<"$mreq" && bad "meta requires Remi" || ok "meta: no Remi"
[ -z "$(rpm -qlp "$meta" | grep -v '^(contains no files)$')" ] && ok "meta ships no files" || bad "meta ships files"

# The preset only acts when tlania-asterisk's %systemd_post runs after tlania-release is on disk;
# the meta package applies it once more at the end of its first install (%pre with $1 = 1
# leaves a marker in /var/lib/rpm-state, %posttrans presets asterisk.service and removes it).
# The scriptlets run here against a stub systemctl and a scratch rpm-state directory.
scripts=$(rpm -qp --scripts "$meta")
part() { awk -v h="$1" 'index($0, h " scriptlet")==1 {on=1; next} / scriptlet( |$)/ {on=0} on' <<<"$scripts"; }
mpre=$(part preinstall); mpost=$(part posttrans)
[ -n "$mpre" ] && [ -n "$mpost" ] && ok "meta has %pre and %posttrans" || bad "meta scriptlets missing"
st=$work/state; mkdir -p "$st/bin" "$st/rpm-state"
printf '#!/bin/sh\necho "systemctl $*" >> "%s/calls"\n' "$st" > "$st/bin/systemctl"; chmod +x "$st/bin/systemctl"
meta_tx() { # <$1 of %pre>: one transaction of the meta package
    rm -f "$st/calls"
    PATH="$st/bin:$PATH" bash -c "${mpre//\/var\/lib\/rpm-state/$st/rpm-state}" pre "$1" >/dev/null 2>&1
    PATH="$st/bin:$PATH" bash -c "${mpost//\/var\/lib\/rpm-state/$st/rpm-state}" posttrans 1 >/dev/null 2>&1
}
meta_tx 1
grep -qx 'systemctl preset asterisk.service' "$st/calls" 2>/dev/null \
    && ok "first install of tlania: systemctl preset asterisk.service" || bad "first install: $(cat "$st/calls" 2>/dev/null)"
[ -z "$(ls -A "$st/rpm-state")" ] && ok "first install: rpm-state marker removed" || bad "marker left: $(ls -A "$st/rpm-state")"
meta_tx 2
[ ! -s "$st/calls" ] && ok "upgrade of tlania: no preset (an admin's disable is kept)" || bad "upgrade: $(cat "$st/calls")"

# --- tlania-branding 
rpm -qlp "$brand" | grep -qx /usr/share/tlania/branding/README.md && ok "branding README" || bad "branding README"
rpm -qlp "$brand" | grep -qx /usr/share/tlania/branding && ok "branding dir owned" || bad "branding dir not owned"
# --- tlania-branding artwork (T6.6): every size, valid image files, no third-party logo
blist=$(rpm -qlp "$brand")
bw=$work/branding; mkdir -p "$bw"
(cd "$bw" && rpm2cpio "$brand" | cpio -idm --quiet) || bad "cannot unpack $brand"
bd=$bw/usr/share/tlania/branding
for f in tlania-wordmark.svg tlania-wordmark-light.svg tlania-mark.svg tlania-spinner.svg favicon.ico; do
    grep -qx "/usr/share/tlania/branding/$f" <<<"$blist" && ok "branding ships $f" || bad "branding misses $f"
done
# PNG size from the IHDR chunk: png_size <file> -> "WxH"
png_size() { od -An -tu1 -j16 -N8 "$1" | awk '{printf "%dx%d", $1*16777216+$2*65536+$3*256+$4, $5*16777216+$6*65536+$7*256+$8}'; }
for s in 32 64 128 256 512; do
    [ "$(png_size "$bd/tlania-mark-$s.png" 2>/dev/null)" = "${s}x$s" ] && ok "tlania-mark-$s.png is ${s}x$s" || bad "tlania-mark-$s.png size"
done
for h in 32 64 128; do
    for v in tlania-wordmark tlania-wordmark-light; do
        [ "$(png_size "$bd/$v-$h.png" 2>/dev/null)" = "$((h*4))x$h" ] && ok "$v-$h.png is $((h*4))x$h" || bad "$v-$h.png size"
    done
done
[ "$(png_size "$bd/tlania-logo-pdf.png" 2>/dev/null)" = 600x150 ] && ok "PDF report logo 600x150" || bad "PDF report logo size"
[ "$(png_size "$bd/tlania-logo-email.png" 2>/dev/null)" = 240x60 ] && ok "e-mail logo 240x60" || bad "e-mail logo size"
[ "$(od -An -tx1 -N4 "$bd/favicon.ico" 2>/dev/null | tr -d ' ')" = 00000100 ] && ok "favicon.ico is an ICO" || bad "favicon.ico header"
for f in "$bd"/*.svg; do
    grep -q '<svg xmlns="http://www.w3.org/2000/svg"' "$f" && ! grep -qiE '<(script|image)|href=' "$f" \
        && ok "$(basename "$f") is a self-contained SVG" || bad "$(basename "$f") not a self-contained SVG"
done
grep -rliE 'almalinux|<text' "$bd"/*.svg >/dev/null && bad "an SVG names another product or embeds text" || ok "SVGs carry no other product name and no text element"

echo "rpm_test: $pass passed, $fail failed"
[ "$fail" = 0 ]
