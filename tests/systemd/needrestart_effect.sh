#!/bin/bash
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Efecto de la política de needrestart de tlania-release en un sistema con systemd como
# PID 1: tras una operación de paquetes no interactiva, un servicio que ejecuta un binario reemplazado se
# reinicia automáticamente, asterisk.service no, y nada espera una respuesta.
# No lo ejecuta .github/ci/deb13.sh (su contenedor no tiene systemd). Ejecútelo como root dentro de un
# contenedor tlania/base:deb13 desechable con los paquetes construidos copiados a un directorio que
# no sea tmpfs (el contenedor base monta /tmp como tmpfs):
#   sudo docker run -d --name tl13-nr --cgroupns host --tmpfs /run --tmpfs /run/lock --tmpfs /tmp \
#       -v /sys/fs/cgroup:/sys/fs/cgroup:rw --stop-signal SIGRTMIN+3 -v "$PWD":/src:ro tlania/base:deb13
#   sudo docker exec tl13-nr bash -c 'cp -r /src /root/src && cd /root/src && bash tests/systemd/needrestart_effect.sh ci-out'
# Uso: needrestart_effect.sh [directorio-con-debs]   (predeterminado: ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
dir=$(cd "${1:-$here/ci-out}" && pwd)
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
[ "$(id -u)" = 0 ] || { echo "FAIL: run as root"; exit 1; }
[ "$(ps -o comm= -p 1)" = systemd ] || { echo "FAIL: systemd is not PID 1"; exit 1; }
# un contenedor desechable, o el constructor QEMU desde cero ya revertido (lab/run-from-zero-qemu.sh crea la marca)
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ -f /run/tlania-throwaway-builder ] ||
    { echo "FAIL: refusing to run outside a throwaway container or builder"; exit 1; }
export DEBIAN_FRONTEND=noninteractive
pick() { ls "$dir"/"$1"_[0-9]*_all.deb 2>/dev/null | sort -V | tail -1; }
rel=$(pick tlania-release); key=$(pick tlania-archive-keyring); brand=$(pick tlania-branding)
[ -f "$rel" ] && [ -f "$key" ] && [ -f "$brand" ] || { echo "FAIL: built .deb packages not in $dir"; exit 1; }
command -v needrestart >/dev/null || { apt-get -qq update && apt-get -y -qq install needrestart >/dev/null </dev/null; } \
    || { echo "FAIL: needrestart not installable"; exit 1; }
apt-get install -y "$key" "$rel" >/dev/null 2>&1 </dev/null && ok "install tlania-release" || { bad "install"; exit 1; }

# dos servicios stub que ejecutan su propia copia de sleep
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
# se reemplazan los binarios bajo los procesos en ejecución (inodo nuevo, como hace una actualización de paquete)
sleep 1
for s in asterisk tlania-stub; do cp /usr/bin/sleep "$lib/$s.new"; mv -f "$lib/$s.new" "$lib/$s"; done
needrestart -b -r l 2>/dev/null | grep -q 'NEEDRESTART-SVC: tlania-stub.service' && ok "needrestart sees the outdated stub" \
    || bad "needrestart does not see the outdated stub"

# cualquier operación de paquetes no interactiva ejecuta needrestart mediante su hook de apt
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
