#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# dahdi_setup_test.sh: comportamiento de fábrica de tlania-dahdi sobre una raíz falsa (DAHDI-04).
#   - tlania-dahdi-setup: dahdi_genconf solo la primera vez, dahdi_cfg, y "fxotune -s" solo cuando
#     /etc/fxotune.conf existe y no está vacío; nunca ejecuta la sintonización (-i, -b, -d).
#   - la semilla chan_dahdi.conf activa el cancelador de eco en [channels].
#   - el postinst escribe la semilla cuando falta y reemplaza /etc/asterisk/chan_dahdi.conf solo cuando es
#     idéntico (sha256) a una semilla publicada antes; un archivo modificado, la semilla actual o un enlace
#     se conservan.
# Las herramientas de DAHDI y de systemd son stubs que registran sus argumentos. El gancho TLANIA_DAHDI_ROOT
# solo cuenta cuando está definido y el uid efectivo no es 0; esta prueba no debe ejecutarse como root.
# Uso: dahdi_setup_test.sh [directorio-con-debs]   (predeterminado: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:-$here/../ci-out}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
deb=$(ls "$dir"/tlania-dahdi_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1)
[ -n "$deb" ] && [ -f "$deb" ] || { echo "FAIL: tlania-dahdi .deb not found in $dir"; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "SKIP: run as a regular user (TLANIA_DAHDI_ROOT is ignored as root)"; exit 0; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
dpkg-deb -x "$deb" "$work/x"; dpkg-deb -e "$deb" "$work/ctl"
setup=$work/x/usr/libexec/tlania-dahdi-setup
seed=$work/x/usr/share/tlania-dahdi/chan_dahdi.conf
seeds=$work/x/usr/share/tlania-dahdi/chan_dahdi.conf.seeds

# stubs: cada uno escribe "nombre argumentos" en $log; dahdi_genconf además deja un system.conf con canales
stub=$work/bin; mkdir -p "$stub"; log=$work/calls.log
for t in modprobe udevadm dahdi_span_assignments dahdi_cfg fxotune deb-systemd-helper deb-systemd-invoke systemctl; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\nexit 0\n' "$t" "$log" > "$stub/$t"
done
printf '#!/bin/sh\necho "dahdi_genconf $*" >> "%s"\nprintf "fxsks=1\\nechocanceller=oslec,1\\n" > "$TLANIA_DAHDI_ROOT/etc/dahdi/system.conf"\n' \
    "$log" > "$stub/dahdi_genconf"
printf '#!/bin/sh\nexit 2\n' > "$stub/getent"
chmod 755 "$stub"/*
calls() { grep -c "^$1\( \|$\)" "$log" 2>/dev/null; }

newroot() {
    r=$work/root$1; rm -rf "$r"
    mkdir -p "$r/sys/bus/dahdi_devices/devices/pci:0000:01:00.0" "$r/etc/dahdi" "$r/etc/asterisk"
    : > "$log"
}
runsetup() { TLANIA_DAHDI_ROOT=$r PATH="$stub:/usr/bin:/bin" /bin/sh "$setup" > "$work/setup.out" 2>&1; }

# 1. primera ejecución con tarjeta: genconf, dahdi_cfg; sin fxotune.conf no se llama a fxotune
newroot 1
runsetup && ok "setup exits 0 with a card" || bad "setup exit code: $(cat "$work/setup.out")"
[ "$(calls dahdi_genconf)" = 1 ] && ok "first boot runs dahdi_genconf once" || bad "dahdi_genconf calls: $(calls dahdi_genconf)"
[ "$(calls dahdi_cfg)" = 1 ] && ok "first boot runs dahdi_cfg" || bad "dahdi_cfg calls: $(calls dahdi_cfg)"
[ "$(calls fxotune)" = 0 ] && ok "no /etc/fxotune.conf: fxotune is not run" || bad "fxotune ran without fxotune.conf: $(grep fxotune "$log")"

# 2. segunda ejecución sobre un system.conf modificado por el operador: no se regenera ni se toca
printf 'fxsks=1\nechocanceller=oslec,1\n# operador\n' > "$r/etc/dahdi/system.conf"
sum=$(sha256sum < "$r/etc/dahdi/system.conf"); : > "$log"
runsetup
[ "$(calls dahdi_genconf)" = 0 ] && ok "second boot does not run dahdi_genconf" || bad "dahdi_genconf ran again"
[ "$(sha256sum < "$r/etc/dahdi/system.conf")" = "$sum" ] && ok "operator system.conf left alone" || bad "system.conf changed"
[ "$(calls dahdi_cfg)" = 1 ] && ok "second boot applies with dahdi_cfg" || bad "dahdi_cfg calls: $(calls dahdi_cfg)"

# 3. fxotune.conf vacío: no se aplica
: > "$r/etc/fxotune.conf"; : > "$log"; runsetup
[ "$(calls fxotune)" = 0 ] && ok "empty fxotune.conf: fxotune is not run" || bad "fxotune ran with an empty fxotune.conf"

# 4. fxotune.conf con valores: exactamente "fxotune -s", después de dahdi_cfg, y nunca la sintonización
printf '3=12,10,0,0,0,0,0,0,0\n' > "$r/etc/fxotune.conf"; : > "$log"; runsetup
[ "$(grep '^fxotune' "$log")" = "fxotune -s" ] && ok "stored values applied with exactly 'fxotune -s'" ||
    bad "fxotune calls: $(grep '^fxotune' "$log" | xargs)"
[ "$(grep -n '^dahdi_cfg' "$log" | cut -d: -f1)" -lt "$(grep -n '^fxotune' "$log" | cut -d: -f1 || echo 0)" ] 2>/dev/null &&
    ok "fxotune -s runs after dahdi_cfg" || bad "order: $(xargs < "$log")"
grep -qE '^fxotune .*-(i|b|d)( |$)' "$log" && bad "fxotune tuning was invoked" || ok "fxotune tuning (-i/-b/-d) never invoked"

# 5. sin canales configurados (sin tarjeta) no se aplica nada, aunque exista fxotune.conf
newroot 5; rmdir "$r/sys/bus/dahdi_devices/devices/pci:0000:01:00.0"
printf '3=12,10,0,0,0,0,0,0,0\n' > "$r/etc/fxotune.conf"; runsetup
[ "$(calls dahdi_cfg)$(calls fxotune)" = 00 ] && ok "no card: neither dahdi_cfg nor fxotune" || bad "no card: $(xargs < "$log")"

# 6. sin TLANIA_DAHDI_ROOT el script usa las rutas reales, no la raíz falsa (el gancho no se activa solo)
newroot 6; printf '3=1\n' > "$r/etc/fxotune.conf"
if [ ! -e /etc/fxotune.conf ] && ! ls /sys/bus/dahdi_devices/devices/* >/dev/null 2>&1; then
    PATH="$stub:/usr/bin:/bin" /bin/sh "$setup" > /dev/null 2>&1
    [ "$(calls dahdi_genconf)$(calls fxotune)" = 00 ] && ok "hook unset: the fake root is not used" || bad "hook unset: $(xargs < "$log")"
else echo "SKIP hook-unset check: this host has DAHDI devices or /etc/fxotune.conf"; fi

# 7. la semilla activa el cancelador de eco en [channels], antes de incluir dahdi-channels.conf
chans=$(sed -n '/^\[channels\]/,/^\[/p' "$seed" 2>/dev/null)
grep -qx 'echocancel=yes' <<< "$chans" && ok "seed [channels]: echocancel=yes" || bad "seed lacks echocancel=yes in [channels]"
grep -qx 'echocancelwhenbridged=no' <<< "$chans" && ok "seed [channels]: echocancelwhenbridged=no" || bad "seed lacks echocancelwhenbridged=no"
grep -qx 'language=es' <<< "$chans" && ok "seed keeps language=es" || bad "seed lost language=es"
[ "$(grep -n '^echocancel=yes' "$seed" | cut -d: -f1)" -lt "$(grep -n '^#include dahdi-channels.conf' "$seed" | cut -d: -f1)" ] 2>/dev/null &&
    ok "echocancel is set before #include dahdi-channels.conf" || bad "echocancel/include order"
grep -q 'chan_dahdi_additional' "$seed" && bad "seed includes chan_dahdi_additional.conf" || ok "seed does not include chan_dahdi_additional.conf"

# 8. lista de semillas anteriores: un único lugar, en el paquete, solo sumas sha256
[ -f "$seeds" ] && ok "ships /usr/share/tlania-dahdi/chan_dahdi.conf.seeds" || bad "missing chan_dahdi.conf.seeds"
grep -vE '^[[:space:]]*(#|$)' "$seeds" 2>/dev/null | grep -qvE '^[0-9a-f]{64}$' && bad "seeds list has a non-sha256 line" ||
    ok "seeds list holds only sha256 sums"

# semillas publicadas antes (0.1.0~alpha3 y 0.1.0~alpha3+1 .. 0.1.0~alpha7+1), byte a byte
old_a3() { printf '%s\n' '; SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>' \
    '; SPDX-License-Identifier: GPL-3.0-or-later' \
    "; Minimal chan_dahdi.conf of tlania-dahdi. The tlaniaPBX module dahdiconfig normally owns this file;" \
    '; the package writes it only when it does not exist. dahdi-channels.conf is generated by' \
    '; dahdi_genconf the first time a card is found.' '[trunkgroups]' '' '[channels]' 'language=es' '#include dahdi-channels.conf'; }
old_a7() { printf '%s\n' '; SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>' \
    '; SPDX-License-Identifier: GPL-3.0-or-later' \
    '; chan_dahdi.conf mínimo de tlania-dahdi. El módulo dahdiconfig de tlaniaPBX normalmente es dueño de este archivo;' \
    '; el paquete lo escribe solo cuando no existe. dahdi-channels.conf lo genera' \
    '; dahdi_genconf la primera vez que se encuentra una tarjeta.' '[trunkgroups]' '' '[channels]' 'language=es' '#include dahdi-channels.conf'; }

# 9. postinst sobre la raíz falsa (la copia extraída del paquete aporta /usr/share/tlania-dahdi)
pi() { TLANIA_DAHDI_ROOT=$work/x PATH="$stub:/usr/bin:/bin" /bin/sh "$work/ctl/postinst" configure "$@" > "$work/pi.out" 2>&1; }
conf=$work/x/etc/asterisk/chan_dahdi.conf; mkdir -p "$work/x/etc/asterisk"
rm -f "$conf"; pi ''
cmp -s "$conf" "$seed" && ok "fresh install: chan_dahdi.conf written from the seed" || bad "fresh install: $(cat "$work/pi.out")"
[ "$(stat -c %a "$conf" 2>/dev/null)" = 640 ] && ok "fresh install: mode 0640" || bad "fresh mode $(stat -c %a "$conf" 2>/dev/null)"

for v in a3 a7; do
    rm -f "$conf"; old_$v > "$conf"; chmod 0660 "$conf"
    grep -qx "$(sha256sum < "$conf" | cut -d' ' -f1)" "$seeds" 2>/dev/null && ok "seed list knows the $v seed" || bad "seed list lacks the $v seed"
    pi 0.1.0~alpha7+1
    cmp -s "$conf" "$seed" && ok "upgrade: unmodified $v seed replaced by the current seed" || bad "upgrade: $v seed not replaced"
    [ "$(stat -c %a "$conf")" = 660 ] && ok "upgrade: $v replacement keeps the file mode" || bad "upgrade mode $(stat -c %a "$conf")"
done

rm -f "$conf"; { old_a7; echo 'busydetect=yes'; } > "$conf"; sum=$(sha256sum < "$conf")
pi 0.1.0~alpha7+1
[ "$(sha256sum < "$conf")" = "$sum" ] && ok "upgrade: operator-modified file left alone" || bad "modified file was rewritten"

rm -f "$conf"; printf '[general]\n#include chan_dahdi_general.conf\n[channels]\n#include chan_dahdi_groups.conf\n' > "$conf"; sum=$(sha256sum < "$conf")
pi 0.1.0~alpha7+1
[ "$(sha256sum < "$conf")" = "$sum" ] && ok "upgrade: file written by the PBX module left alone" || bad "PBX file was rewritten"

rm -f "$conf"; cp "$seed" "$conf"; touch -d '2026-01-01 00:00' "$conf"; before=$(stat -c %Y "$conf")
pi 0.1.0~alpha7+1
[ "$(stat -c %Y "$conf")" = "$before" ] && cmp -s "$conf" "$seed" && ok "upgrade: current seed left untouched" || bad "current seed rewritten"

rm -f "$conf"; old_a7 > "$work/x/etc/asterisk/elsewhere.conf"; ln -s elsewhere.conf "$conf"
pi 0.1.0~alpha7+1
[ -L "$conf" ] && old_a7 | cmp -s - "$work/x/etc/asterisk/elsewhere.conf" && ok "upgrade: symlink and its target left alone" || bad "symlink replaced or target rewritten"
left=$(find "$work/x/etc/asterisk" -mindepth 1 ! -name chan_dahdi.conf ! -name elsewhere.conf)
[ -z "$left" ] && ok "postinst leaves no temporary files" || bad "postinst left temporary files: $left"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
