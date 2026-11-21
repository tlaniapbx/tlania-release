# Tlania branding assets

Artwork of the `tlania-branding` package, installed in `/usr/share/tlania/branding/`.
Everything here is original Tlania work (GPL-3.0-or-later, like the rest of tlania-release):
the wordmark is monoline lettering drawn as SVG strokes, no font is embedded.

| File | Use |
|---|---|
| `tlania-wordmark.svg`, `tlania-wordmark-{32,64,128}.png` | wordmark on light backgrounds (PNG named by height) |
| `tlania-wordmark-light.svg`, `tlania-wordmark-light-{32,64,128}.png` | wordmark on dark backgrounds (login, sidebar) |
| `tlania-mark.svg`, `tlania-mark-{32,64,128,256,512}.png` | square mark (app icon, avatars) |
| `tlania-spinner.svg` | animated loading indicator (dashboard) |
| `favicon.ico` | 16, 32 and 48 px favicon |
| `tlania-logo-pdf.png` | PDF report logo (600 x 150) |
| `tlania-logo-email.png` | e-mail template logo (240 x 60) |

The framework themes carry copies under `themes/*/images/tlania/`. To replace the artwork,
replace the SVG masters in `src/branding/` of tlania-release, run `src/branding/render.sh`
(rsvg-convert and ImageMagick) and copy the files the themes use.

These assets never include AlmaLinux OS logos (AlmaLinux trademark policy) nor the logos of
the projects Tlania derives from.
