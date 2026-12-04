#!/bin/sh
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# product-version.sh DEBVER: la versión legible del producto a partir de la versión Debian de
# tlania-release (la usa debian/rules para /etc/tlania-release, /etc/issue.d/tlania.issue y
# /etc/motd.d/tlania). Misma gramática que product_version de tlania-distro (iso/lib/iso-build.sh):
# 0.1.0~alpha4+1 -> "0.1.0 alpha.4", 0.1.0~beta1 -> "0.1.0 beta.1", 0.1.0~beta1~rc2 -> "0.1.0 beta.1 rc2",
# 0.1.0 -> "0.1.0". Se descarta una época; un "+N" final es una revisión de empaquetado de la misma
# versión del producto. Cualquier otra forma termina con error.
# product-version.sh --prerelease DEBVER: estado 0 si la versión es preliminar (alpha, beta o rc).
set -eu
pre=0
if [ "${1:-}" = --prerelease ]; then pre=1; shift; fi
v=${1:-}
v=${v#*:}
echo "$v" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+(~(alpha|beta)[0-9]+)?(~rc[0-9]+)?(\+[0-9]+)?' || {
    echo "product-version.sh: '${1:-}' is not x.y.z[~alphaN|~betaN][~rcN][+N]" >&2
    exit 1
}
v=${v%+*}
if [ "$pre" = 1 ]; then
    case $v in *~*) exit 0 ;; *) exit 1 ;; esac
fi
echo "$v" | sed -E 's/~(alpha|beta)([0-9]+)/ \1.\2/; s/~rc([0-9]+)/ rc\1/'
