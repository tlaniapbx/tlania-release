#!/bin/sh
# Copyright (C) 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
#
# SPDX-FileCopyrightText: 2026 Evert Daniel Romero Garrido <tlaniapbx@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
# Regenerates the raster Tlania artwork from the SVG masters in this directory.
# Needs rsvg-convert (librsvg) and ImageMagick 7 (magick). Run from any directory.
set -eu
cd "$(dirname "$0")"
for s in 32 64 128 256 512; do
    rsvg-convert -w "$s" -h "$s" tlania-mark.svg -o "tlania-mark-$s.png"
done
# wordmark PNGs: height x4 = width (viewBox 256x64)
for h in 32 64 128; do
    rsvg-convert -h "$h" tlania-wordmark.svg -o "tlania-wordmark-$h.png"
    rsvg-convert -h "$h" tlania-wordmark-light.svg -o "tlania-wordmark-light-$h.png"
done
# PDF report logo (TCPDF embeds PNG) and e-mail template logo (light backgrounds)
rsvg-convert -w 600 tlania-wordmark.svg -o tlania-logo-pdf.png
rsvg-convert -w 240 tlania-wordmark.svg -o tlania-logo-email.png
# favicon: 16, 32 and 48 px
rsvg-convert -w 16 -h 16 tlania-mark.svg -o fav16.png
rsvg-convert -w 48 -h 48 tlania-mark.svg -o fav48.png
magick fav16.png tlania-mark-32.png fav48.png favicon.ico
rm -f fav16.png fav48.png
# strip timestamps so a re-run produces the same bytes
for f in *.png; do magick "$f" -strip -define png:exclude-chunks=date,time "$f"; done
