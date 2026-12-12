#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# product_version_test.sh: debian/product-version.sh convierte la versión Debian de tlania-release en la
# versión legible del producto que usan /etc/tlania-release, /etc/issue.d/tlania.issue y /etc/motd.d/tlania,
# con la misma gramática que product_version de tlania-distro (iso/lib/iso-build.sh):
# 0.1.0~alpha4+1 -> "0.1.0 alpha.4", 0.1.0~beta1 -> "0.1.0 beta.1". Sin construir paquetes.
#   bash tests/product_version_test.sh
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
s=$here/debian/product-version.sh
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }

while read -r deb want; do
    want=${want//_/ }
    got=$(sh "$s" "$deb" 2>/dev/null)
    [ "$got" = "$want" ] && ok "product-version $deb -> '$want'" || bad "product-version $deb -> '$got', want '$want'"
done <<'TABLE'
0.1.0~alpha4+1 0.1.0_alpha.4
0.1.0~alpha4 0.1.0_alpha.4
0.1.0~alpha3+1 0.1.0_alpha.3
0.1.0~beta1 0.1.0_beta.1
0.1.0~beta2 0.1.0_beta.2
1:0.2.0~beta3 0.2.0_beta.3
0.1.0~beta1~rc2 0.1.0_beta.1_rc2
0.1.0~rc1 0.1.0_rc1
0.1.0 0.1.0
0.1.0+2 0.1.0
TABLE
for deb in 0.1.0~gamma1 0.1 0.1.0-1 '0.1.0~alpha' '' '0.1.0~alpha3+x'; do
    sh "$s" "$deb" >/dev/null 2>&1 && bad "product-version '$deb' accepted" || ok "product-version '$deb' refused"
done
# prerelease: alpha, beta y rc son versiones preliminares; 0.1.0 y 0.1.0+2 no
for deb in 0.1.0~alpha4+1 0.1.0~beta1 0.1.0~rc1; do
    sh "$s" --prerelease "$deb" && ok "$deb is a prerelease" || bad "$deb is not reported as a prerelease"
done
for deb in 0.1.0 0.1.0+2; do
    sh "$s" --prerelease "$deb" && bad "$deb reported as a prerelease" || ok "$deb is a final release"
done

# la versión del changelog se acepta y debian/rules la usa (sin literales de versión en las plantillas)
cv=$(dpkg-parsechangelog -l "$here/debian/changelog" -SVersion 2>/dev/null)
[ -n "$cv" ] && sh "$s" "$cv" >/dev/null 2>&1 && ok "changelog version $cv maps to $(sh "$s" "$cv")" \
    || bad "changelog version '$cv' refused"
grep -q 'debian/product-version.sh' "$here/debian/rules" && ok "debian/rules derives the product version with debian/product-version.sh" \
    || bad "debian/rules does not use debian/product-version.sh"
for f in src/tlania.issue src/tlania.motd debian/rules; do
    grep -nE '[0-9]+\.[0-9]+\.[0-9]+ (alpha|beta)|prueba de concepto' "$here/$f" | grep -v '^[0-9]*:#' | grep -q . \
        && bad "$f holds a fixed product version or 'prueba de concepto'" || ok "$f holds no fixed product version"
done

echo "product_version_test: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
