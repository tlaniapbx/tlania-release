#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Metadatos y contenido de los paquetes .deb construidos tlania-release, tlania-archive-keyring, tlania (meta) y
# tlania-branding.
# El sistema operativo sigue siendo Debian sin modificar: ningún binario entrega ni desvía un archivo de
# identidad del sistema operativo, y ningún nombre de paquete, descripción o campo de proveedor se llama a sí mismo Debian.
# Uso: deb_test.sh [directorio-con-debs]   (predeterminado: ci-out/)
# Opcional: TLANIA_SIGNED_FIXTURE=<dir> con un InRelease (y Release + Release.gpg) firmado
# con la llave de lanzamiento real; el llavero entregado debe verificarlo con sqv. Las
# firmas de Release no se pueden producir en CI (la llave vive fuera de línea), por lo que CI omite ese bloque.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:-$here/../ci-out}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
pick() { ls "$dir"/"$1"_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1; }
rel=$(pick tlania-release); key=$(pick tlania-archive-keyring); meta=$(pick tlania); brand=$(pick tlania-branding)
for v in rel key meta brand; do
    [ -n "${!v}" ] && [ -f "${!v}" ] || { echo "FAIL: $v .deb not found in $dir"; exit 1; }
done
# La huella fijada aquí es la llave de lanzamiento de Tlania (docs/release/key-rotation.md en
# tlania-distro); cámbiela solo junto con una rotación de llaves.
FPR=A6D248297AB2E6CEE70A5C5E755FC7779BC99E1A
# URL base del repositorio: GitHub Pages de tlaniapbx/tlania-repo (docs/release/repository.md en
# tlania-distro). Una sola constante, que también es el contrato con release.yml.
BASE=https://tlaniapbx.github.io/tlania-repo
KEYRING=/usr/share/keyrings/tlania-archive-keyring.pgp
D23_ES='Tlania se distribuye con paquetes de Debian 13; Tlania no es Debian ni está respaldada por el proyecto Debian.'
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# files <deb>: "<modo> <ruta>" por entrada, directorios con una diagonal final, sin "." inicial
files() { dpkg-deb -c "$1" | awk '{p=$6; sub(/^\./,"",p); print $1, p}'; }
paths() { files "$1" | awk '{print $2}'; }
field() { dpkg-deb -f "$1" "$2"; }
ver=$(field "$rel" Version)

# --- identidad: todos los binarios
for deb in "$rel" "$key" "$meta" "$brand"; do
    p=$(field "$deb" Package)
    for f in /etc/os-release /usr/lib/os-release /etc/debian_version /etc/issue /etc/motd \
             /etc/dpkg/origins/default /etc/apt/sources.list; do
        paths "$deb" | grep -qx "$f" && bad "$p ships $f" || ok "$p does not ship $f"
    done
    paths "$deb" | grep -q '^/etc/apt/trusted\.gpg' && bad "$p ships a file under /etc/apt/trusted.gpg*" \
        || ok "$p ships nothing under /etc/apt/trusted.gpg.d"
    [ "$(field "$deb" Architecture)" = all ] && ok "$p is Architecture: all" || bad "$p architecture"
    [ "$(field "$deb" Version)" = "$ver" ] && ok "$p version $ver" || bad "$p version $(field "$deb" Version)"
    # la oración de Debian es el único lugar donde una descripción puede nombrar a Debian
    desc=$(field "$deb" Description | sed -e 's/^ \.$//' -e 's/^ //' | tr '\n' ' ' | tr -s ' ')
    desc=${desc//"$D23_ES"/}
    for f in Package Vendor Maintainer; do
        field "$deb" "$f" | grep -qi debian && bad "$p $f names Debian" || ok "$p $f does not name Debian"
    done
    grep -qi debian <<<"$desc" && bad "$p Description names Debian outside the allowed sentence" \
        || ok "$p Description names Debian only in the allowed sentence"
    for f in Provides Conflicts Replaces Breaks Pre-Depends; do
        [ -z "$(field "$deb" "$f")" ] && ok "$p has no $f" || bad "$p has $f: $(field "$deb" "$f")"
    done
    mkdir -p "$work/ctl-$p"; dpkg-deb -e "$deb" "$work/ctl-$p"
done
[ "$(dpkg --compare-versions "$ver" lt 0.1.0 && echo y)" = y ] && ok "version $ver sorts before 0.1.0" \
    || bad "version $ver does not sort before the final 0.1.0"

# --- tlania-archive-keyring: un llavero público binario, nada más, sin script de mantenedor
klist=$(files "$key" | grep -v '/$' | grep -v ' /usr/share/doc/')
[ "$(awk '{print $2}' <<<"$klist")" = "$KEYRING" ] && ok "keyring package ships only $KEYRING (+ doc)" \
    || bad "keyring package payload: $(awk '{print $2}' <<<"$klist" | xargs)"
[ "$(awk '{print $1}' <<<"$klist")" = "-rw-r--r--" ] && ok "keyring mode 0644" || bad "keyring mode $(awk '{print $1}' <<<"$klist")"
compgen -G "$work/ctl-tlania-archive-keyring/*" | grep -qE '/(pre|post)(inst|rm)$' && bad "keyring has a maintainer script" \
    || ok "keyring has no maintainer script"
[ -s "$work/ctl-tlania-archive-keyring/conffiles" ] && bad "keyring is a conffile" || ok "keyring is not a conffile"
dpkg-deb -x "$key" "$work/key"
kr=$work/key$KEYRING
grep -aq 'BEGIN PGP' "$kr" && bad "keyring is armored" || ok "keyring is binary OpenPGP"
if command -v gpg >/dev/null; then
    export GNUPGHOME=$work/gnupg; mkdir -m 700 "$GNUPGHOME"
    got=$(gpg --batch --with-colons --show-keys "$kr" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
    [ "$got" = "$FPR" ] && ok "keyring primary fingerprint $FPR" || bad "keyring fingerprint: $got"
    [ "$(gpg --batch --with-colons --show-keys "$kr" 2>/dev/null | grep -c '^pub')" = 1 ] \
        && ok "keyring holds one certificate" || bad "keyring certificate count"
    pk=$(gpg --batch --list-packets "$kr" 2>/dev/null)
    grep -qi 'secret' <<<"$pk" && bad "keyring holds secret key packets" || ok "no secret key packet"
    grep -q 'public key packet' <<<"$pk" && ok "keyring holds public key packets" || bad "no public key packet"
else
    bad "gpg not installed: keyring not checked"
fi
if [ -n "${TLANIA_SIGNED_FIXTURE:-}" ]; then
    if command -v sqv >/dev/null; then
        out=$(sqv --keyring "$kr" --cleartext --output "$work/verified" "$TLANIA_SIGNED_FIXTURE/InRelease" 2>&1)
        [ "$out" = "$FPR" ] && ok "sqv: shipped keyring verifies the signed InRelease fixture" || bad "sqv InRelease: $out"
        if [ -f "$TLANIA_SIGNED_FIXTURE/Release.gpg" ]; then
            out=$(sqv --keyring "$kr" --signature-file "$TLANIA_SIGNED_FIXTURE/Release.gpg" "$TLANIA_SIGNED_FIXTURE/Release" 2>&1)
            [ "$out" = "$FPR" ] && ok "sqv: shipped keyring verifies Release.gpg" || bad "sqv Release.gpg: $out"
        fi
        sed 's/^Suite: .*/Suite: tampered/' "$TLANIA_SIGNED_FIXTURE/InRelease" > "$work/tampered"
        sqv --keyring "$kr" --cleartext --output "$work/v2" "$work/tampered" >/dev/null 2>&1 \
            && bad "sqv accepts a tampered InRelease" || ok "sqv rejects a tampered InRelease"
    else
        bad "TLANIA_SIGNED_FIXTURE set but sqv is not installed"
    fi
else
    echo "SKIP signed InRelease fixture (TLANIA_SIGNED_FIXTURE not set; signing is offline)"
fi

# --- contenido de tlania-release
rlist=$(files "$rel")
for f in /usr/share/tlania-release/tlania.sources /etc/apt/preferences.d/tlania /etc/tlania-release \
         /etc/issue.d/tlania.issue /etc/motd.d/tlania /etc/dpkg/origins/tlania \
         /etc/apt/apt.conf.d/52tlania-unattended-upgrades /etc/needrestart/conf.d/50-tlania.conf \
         /etc/apt/listchanges.conf.d/tlania.conf; do
    m=$(awk -v f="$f" '$2==f {print $1}' <<<"$rlist")
    [ "$m" = "-rw-r--r--" ] && ok "tlania-release ships $f (0644)" || bad "tlania-release $f: mode '${m:-missing}'"
done
# nada más bajo /etc: sin restos de dnf, sin preset del sistema, sin fragmento del kernel de DAHDI
extra=$(awk '$2 ~ /^\/etc\// && $2 !~ /\/$/ {print $2}' <<<"$rlist" | grep -vxE \
    '/etc/apt/preferences.d/tlania|/etc/tlania-release|/etc/issue.d/tlania.issue|/etc/motd.d/tlania|/etc/dpkg/origins/tlania|/etc/apt/apt.conf.d/52tlania-unattended-upgrades|/etc/needrestart/conf.d/50-tlania.conf|/etc/apt/listchanges.conf.d/tlania.conf')
[ -z "$extra" ] && ok "tlania-release ships no other file under /etc" || bad "unexpected files: $(xargs <<<"$extra")"
grep -q 'system-preset\|yum.repos.d\|rpm-gpg\|53tlania-dahdi' <<<"$rlist" && bad "tlania-release ships an EL10 or DAHDI file" \
    || ok "no EL10 leftovers and no DAHDI kernel snippet"
conff=$(cat "$work/ctl-tlania-release/conffiles" 2>/dev/null)
for f in /etc/tlania-release /etc/apt/preferences.d/tlania /etc/dpkg/origins/tlania /etc/issue.d/tlania.issue \
         /etc/motd.d/tlania /etc/apt/apt.conf.d/52tlania-unattended-upgrades /etc/needrestart/conf.d/50-tlania.conf \
         /etc/apt/listchanges.conf.d/tlania.conf; do
    grep -qx "$f" <<<"$conff" && ok "$f is a conffile" || bad "$f is not a conffile"
done
# tlania.sources lo coloca ucf, no dpkg: un conffile simple editado por el cambio de canal
# hace que la siguiente actualización se detenga en la pregunta del conffile (observado: "end of file on stdin
# at conffile prompt" con DEBIAN_FRONTEND=noninteractive)
grep -q 'tlania.sources' <<<"$conff" && bad "tlania.sources is a dpkg conffile" || ok "tlania.sources is not a dpkg conffile"
pi=$work/ctl-tlania-release/postinst; pr=$work/ctl-tlania-release/postrm
grep -qE 'ucf +"?/usr/share/tlania-release/tlania\.sources"? +"?/etc/apt/sources\.list\.d/tlania\.sources' "$pi" 2>/dev/null \
    && ok "postinst places tlania.sources with ucf" || bad "postinst: no ucf call for tlania.sources"
grep -q 'ucfr .*tlania-release' "$pi" 2>/dev/null && ok "postinst registers tlania.sources (ucfr)" || bad "postinst: no ucfr"
grep -q 'purge' "$pr" 2>/dev/null && grep -q 'sources.list.d/tlania.sources' "$pr" \
    && ok "postrm purge removes tlania.sources" || bad "postrm: purge does not remove tlania.sources"
rdeps=$(field "$rel" Depends | tr ',' '\n' | sed 's/^ *//' | awk '{print $1}' | sort | xargs)
[ "$rdeps" = "tlania-archive-keyring ucf" ] && ok "tlania-release Depends: tlania-archive-keyring, ucf" \
    || bad "tlania-release Depends: $(field "$rel" Depends)"
dpkg-deb -x "$rel" "$work/rel"
r=$work/rel
# nombre y versión del producto derivados de la versión del paquete (debian/product-version.sh, cuya tabla
# prueba tests/product_version_test.sh): 0.1.0~alpha4+1 -> "Tlania PBX 0.1.0 alpha.4"
pv=$(sh "$here/../debian/product-version.sh" "$ver")
product="Tlania PBX $pv"
[ -n "$pv" ] && ok "product version of $ver: $pv" || bad "debian/product-version.sh refuses $ver"
[ "$(cat "$r/etc/tlania-release")" = "$product" ] && ok "/etc/tlania-release = $product" \
    || bad "/etc/tlania-release content: $(cat "$r/etc/tlania-release"), want $product"
[ "$(wc -l < "$r/etc/tlania-release")" = 1 ] && ok "/etc/tlania-release is one line" || bad "/etc/tlania-release lines"
[ "$(head -1 "$r/etc/issue.d/tlania.issue")" = "$product (basada en Issabel) - \\n" ] \
    && ok "issue: $product (basada en Issabel) - \\n" || bad "issue banner: $(head -1 "$r/etc/issue.d/tlania.issue")"
grep -qxF 'Interfaz web: https://\4/' "$r/etc/issue.d/tlania.issue" && ok "issue names the web interface" || bad "issue web interface line"
grep -qx "$product, central telefónica basada en Issabel." "$r/etc/motd.d/tlania" \
    && ok "motd: $product, central telefónica basada en Issabel." || bad "motd product line"
if sh "$here/../debian/product-version.sh" --prerelease "$ver"; then
    grep -qx 'Versión preliminar: no apta para producción.' "$r/etc/motd.d/tlania" \
        && ok "motd warns that $pv is a prerelease" || bad "motd prerelease warning missing"
else
    grep -q 'no apta para producción' "$r/etc/motd.d/tlania" && bad "motd warns on the final release $pv" \
        || ok "motd has no prerelease warning on $pv"
fi
grep -qi 'prueba de concepto' "$r/etc/issue.d/tlania.issue" "$r/etc/motd.d/tlania" \
    && bad "banners still say 'prueba de concepto'" || ok "banners do not say 'prueba de concepto'"
grep -n '@[A-Z]*@' "$r/etc/tlania-release" "$r/etc/issue.d/tlania.issue" "$r/etc/motd.d/tlania" \
    && bad "banners keep a template placeholder" || ok "banners keep no template placeholder"
grep -qF "$D23_ES" <<<"$(tr '\n' ' ' < "$r/etc/motd.d/tlania" | tr -s ' ')" && ok "motd carries the Debian sentence" || bad "motd Debian sentence"
grep -qi 'almalinux' "$r/etc/motd.d/tlania" "$r/etc/issue.d/tlania.issue" && bad "banners name AlmaLinux" || ok "banners do not name AlmaLinux"

# --- orígenes de dpkg: Tlania con Parent Debian
o=$r/etc/dpkg/origins/tlania
grep -qx 'Vendor: Tlania' "$o" && ok "origins Vendor: Tlania" || bad "origins Vendor"
grep -qx 'Parent: Debian' "$o" && ok "origins Parent: Debian" || bad "origins Parent"
grep -qx 'Vendor-URL: https://github.com/tlaniapbx/tlania-distro' "$o" && ok "origins Vendor-URL" || bad "origins Vendor-URL"
grep -qx 'Bugs: https://github.com/tlaniapbx/tlania-distro/issues' "$o" && ok "origins Bugs" || bad "origins Bugs"
# el hogar oficial es tlaniapbx; todo propietario de github nombrado por un archivo instalado es tlaniapbx
bad_owner=$(grep -rhoIE 'github\.(com|io)/[A-Za-z0-9-]+|[A-Za-z0-9-]+\.github\.io' "$r/etc" "$r/usr/share/tlania-release" 2>/dev/null \
    | grep -vE '^(github\.(com|io)/tlaniapbx|tlaniapbx\.github\.io)$' | sort -u | xargs)
[ -z "$bad_owner" ] && ok "every GitHub owner in the installed files is tlaniapbx" \
    || bad "an installed file names another GitHub owner: $bad_owner"

# --- fuentes deb822: estrofa <suite> <type> -> campos de la estrofa seleccionada por Types y Suites
src=$r/usr/share/tlania-release/tlania.sources
stanza() {
    awk -v s="$1" -v t="$2" '
        function flush() { if (ty==t && su==s) printf "%s", buf; buf=""; ty=""; su="" }
        /^#/ {next}
        /^[[:space:]]*$/ {flush(); next}
        { buf = buf $0 "\n" }
        /^Types:/ {ty=$2} /^Suites:/ {su=$2}
        END {flush()}' "$src"
}
get() { stanza "$1" "$2" | awk -v k="$3:" '$1==k {sub(/^[^:]*:[[:space:]]*/,""); print}'; }
expect() { # <suite> <type> <field> <value>
    local got; got=$(get "$1" "$2" "$3")
    [ "$got" = "$4" ] && ok "[$2 $1] $3: $4" || bad "[$2 $1] $3: expected '$4', got '$got'"
}
for s in "tlania-13-testing deb yes" "tlania-13 deb no" "tlania-13-testing deb-src no"; do
    set -- $s
    expect "$1" "$2" Types "$2"
    expect "$1" "$2" URIs "$BASE/debian"
    expect "$1" "$2" Suites "$1"
    expect "$1" "$2" Components main
    expect "$1" "$2" Signed-By "$KEYRING"
    expect "$1" "$2" Enabled "$3"
done
expect tlania-13-testing deb Architectures amd64
expect tlania-13 deb Architectures amd64
[ "$(grep -c '^Types:' "$src")" = 3 ] && ok "exactly three stanzas" || bad "stanza count $(grep -c '^Types:' "$src")"
[ "$(grep -c '^Signed-By:' "$src")" = 3 ] && ok "every stanza has Signed-By" || bad "Signed-By count"
grep -v '^#' "$src" | grep -qiE '^(Trusted|Allow-Insecure|Allow-Weak|Allow-Downgrade-To-Insecure)' \
    && bad "sources weaken verification" || ok "no Trusted:/Allow-Insecure field"
[ "$(grep -v '^#' "$src" | awk '/^Types:/{print $2}' | xargs)" = "deb deb deb-src" ] \
    && ok "stanza order: testing, stable, source" || bad "stanza order"
grep -q '^#.*A6D2 4829 7AB2 E6CE E70A  5C5E 755F C777 9BC9 9E1A' "$src" && ok "sources header carries the fingerprint" \
    || bad "sources header fingerprint"
grep -q '^#.*hasta la primera versión final\.$' "$src" && grep -q '^# Las versiones preliminares de Tlania PBX (alpha, beta y rc) se publican solo en tlania-13-testing' "$src" \
    && ok "sources header: prereleases only in testing, stable empty until the first final release" || bad "sources header stable-suite sentence"

# --- APT pin: Tlania origin 600, forky never
pin=$r/etc/apt/preferences.d/tlania
pinof() { awk -v p="$1" 'BEGIN{RS=""} $0 ~ "Pin: "p"\n" {for(i=1;i<=NF;i++) if($i=="Pin-Priority:") print $(i+1)}' "$pin"; }
[ "$(pinof 'release o=Tlania')" = 600 ] && ok "pin o=Tlania 600" || bad "pin o=Tlania: $(pinof 'release o=Tlania')"
[ "$(pinof 'release n=forky')" = -1 ] && ok "pin n=forky -1" || bad "pin n=forky: $(pinof 'release n=forky')"
[ "$(grep -c '^Package: \*$' "$pin")" = 2 ] && [ "$(grep -c '^Pin:' "$pin")" = 2 ] && ok "pin: two stanzas, Package: *" \
    || bad "pin stanzas"

# --- unattended-upgrades y los drop-ins de needrestart
uu=$r/etc/apt/apt.conf.d/52tlania-unattended-upgrades
grep -qx '#clear Unattended-Upgrade::Origins-Pattern;' "$uu" && ok "u-u: clears the stock Origins-Pattern" || bad "u-u: no #clear"
[ "$(grep -c 'origin=' "$uu")" = 1 ] && grep -qF '"origin=Debian,codename=${distro_codename}-security,label=Debian-Security";' "$uu" \
    && ok "u-u: one pattern, Debian security only" || bad "u-u: origin patterns"
grep -qx 'Unattended-Upgrade::Automatic-Reboot "false";' "$uu" && ok "u-u: no automatic reboot" || bad "u-u: reboot"
grep -qx 'APT::Periodic::Update-Package-Lists "1";' "$uu" && grep -qx 'APT::Periodic::Unattended-Upgrade "1";' "$uu" \
    && ok "u-u: periodic update and upgrade on" || bad "u-u: APT::Periodic"
grep -qi 'tlania' <<<"$(grep -v '^//' "$uu")" && bad "u-u: a Tlania origin is upgraded unattended" || ok "u-u: no Tlania origin"
nr=$r/etc/needrestart/conf.d/50-tlania.conf
grep -qE "^\\\$nrconf\{restart\} = 'a';" "$nr" && ok "needrestart: automatic restart mode" || bad "needrestart: restart mode"
grep -qF '$nrconf{override_rc}->{qr(^asterisk\.service$)} = 0;' "$nr" && ok "needrestart: asterisk.service never restarted" \
    || bad "needrestart: asterisk override"
if command -v perl >/dev/null; then
    perl -c "$nr" >/dev/null 2>&1 && ok "needrestart drop-in parses (perl -c)" || bad "needrestart drop-in: perl -c"
fi
# apt-listchanges (tasksel estándar) nunca descarga changelogs por la red: su
# apt-listchanges.timer cada hora de otro modo ejecuta "apt-get changelog" por cada paquete sin
# changelog local (consultas a metadata.ftp-master.debian.org)
lc=$r/etc/apt/listchanges.conf.d/tlania.conf
[ "$(grep -v '^[#;]' "$lc" 2>/dev/null | grep -v '^[[:space:]]*$' | xargs)" = "[apt] no_network=true" ] \
    && ok "apt-listchanges drop-in: [apt] no_network=true, nothing else" \
    || bad "apt-listchanges drop-in: $(grep -v '^[#;]' "$lc" 2>/dev/null | xargs)"
cat "$work"/ctl-tlania-release/{preinst,postinst,prerm,postrm} 2>/dev/null | grep -qE 'systemctl|update-rc\.d|deb-systemd' \
    && bad "tlania-release maintainer scripts touch services" || ok "tlania-release maintainer scripts do not touch services"

# --- tlania metapackage
mdeps=$(field "$meta" Depends | tr ',' '\n' | sed -e 's/^ *//' -e 's/ *$//' | sort)
exp=$(sed "s/\${binary:Version}/$ver/" "$here/expected-meta-depends.txt" | sort)
[ "$mdeps" = "$exp" ] && ok "tlania Depends = tests/expected-meta-depends.txt" \
    || { bad "tlania Depends differ:"; diff <(echo "$exp") <(echo "$mdeps"); }
grep -qiE 'issabel|dahdi' <<<"$mdeps" && bad "tlania depends on an issabel or DAHDI package" || ok "meta: no issabel, no DAHDI"
# los temas web de la ISO son tlania y tlania3 (tlania-theme); farsi_rtl (tlania-framework-themes-extra) ya no se instala
grep -qx 'tlania-theme' <<<"$mdeps" && ok "meta: tlania-theme (tlania, tlania3)" || bad "tlania does not depend on tlania-theme"
grep -qx 'tlania-framework-themes-extra\( .*\)\?' <<<"$mdeps" && bad "tlania depends on tlania-framework-themes-extra" || ok "meta: no tlania-framework-themes-extra"
# Tlania Meet se retiró de esta versión: una instalación nueva no instala tlania-extras
grep -qx 'tlania-extras\( .*\)\?' <<<"$mdeps" && bad "tlania depends on tlania-extras (Tlania Meet, EXT-001)" || ok "meta: no tlania-extras (EXT-001)"
mrec=$(field "$meta" Recommends | tr ',' '\n' | sed 's/^ *//' | sort | xargs)
# texto a voz: el módulo Mensajes de voz sintetizada es un módulo de Tlania (Depends, arriba); el motor Piper
# (binario solo amd64) y sus voces van en Recommends, como los recomienda el propio módulo
[ "$mrec" = "certbot roundcube spamassassin tlania-piper tlania-piper-voices-es-mx" ] \
    && ok "tlania Recommends: certbot roundcube spamassassin tlania-piper tlania-piper-voices-es-mx" || bad "tlania Recommends: $mrec"
grep -qx 'tlaniapbx-module-ttsprompts' <<<"$mdeps" && ok "meta: tlaniapbx-module-ttsprompts (Text to Speech menu entry)" \
    || bad "tlania does not depend on tlaniapbx-module-ttsprompts"
[ -z "$(paths "$meta" | grep -v '/$' | grep -v '^/usr/share/doc/tlania/')" ] && ok "meta ships only /usr/share/doc/tlania/" \
    || bad "meta ships files: $(paths "$meta" | grep -v '/$' | grep -v '^/usr/share/doc/tlania/' | xargs)"
compgen -G "$work/ctl-tlania/*" | grep -qE '/(pre|post)(inst|rm)$' && bad "meta has a maintainer script" || ok "meta has no maintainer script"
[ "$(field "$meta" Section)" = metapackages ] && ok "meta Section: metapackages" || bad "meta Section"

# --- arte de tlania-branding: cada tamaño, archivos de imagen válidos, sin logotipo de terceros
blist=$(paths "$brand")
bd=$work/branding/usr/share/tlania/branding
dpkg-deb -x "$brand" "$work/branding"
grep -qx /usr/share/tlania/branding/README.md <<<"$blist" && ok "branding README" || bad "branding README"
grep -qx /usr/share/tlania/branding/ <<<"$blist" && ok "branding dir owned" || bad "branding dir not owned"
[ "$(grep -c '^/usr/share/tlania/branding/[^/]*[^/]$' <<<"$blist")" = 19 ] && ok "branding ships 18 artwork files + README.md" \
    || bad "branding file count $(grep -c '^/usr/share/tlania/branding/[^/]*[^/]$' <<<"$blist")"
grep -q 'render.sh' <<<"$blist" && bad "branding ships render.sh" || ok "render.sh not installed"
for f in tlania-wordmark.svg tlania-wordmark-light.svg tlania-mark.svg tlania-spinner.svg favicon.ico; do
    grep -qx "/usr/share/tlania/branding/$f" <<<"$blist" && ok "branding ships $f" || bad "branding misses $f"
done
# tamaño del PNG a partir del fragmento IHDR: png_size <archivo> -> "AxA"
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
grep -rliE 'almalinux|debian|<text' "$bd"/*.svg >/dev/null && bad "an SVG names another product or embeds text" \
    || ok "SVGs carry no other product name and no text element"

echo "deb_test: $pass passed, $fail failed"
[ "$fail" = 0 ]
