# Recursos gráficos de la marca Tlania

Arte del paquete `tlania-branding`, instalado en `/usr/share/tlania/branding/`.
Todo lo que hay aquí es obra original de Tlania. El arte (SVG, PNG e ICO) se distribuye bajo CC-BY-SA-4.0
(decisión D-H del propietario, UL-058); el script `render.sh` es GPL-3.0-or-later, como el resto de tlania-release.
El nombre y el logotipo de Tlania, como marca, no se licencian con esa concesión.
El logotipo es un rotulado de línea uniforme dibujado con trazos SVG, no incrusta ninguna fuente.

| Archivo | Uso |
|---|---|
| `tlania-wordmark.svg`, `tlania-wordmark-{32,64,128}.png` | logotipo sobre fondos claros (PNG nombrado por altura) |
| `tlania-wordmark-light.svg`, `tlania-wordmark-light-{32,64,128}.png` | logotipo sobre fondos oscuros (inicio de sesión, barra lateral) |
| `tlania-mark.svg`, `tlania-mark-{32,64,128,256,512}.png` | marca cuadrada (icono de aplicación, avatares) |
| `tlania-spinner.svg` | indicador de carga animado (tablero) |
| `favicon.ico` | favicon de 16, 32 y 48 px |
| `tlania-logo-pdf.png` | logotipo para reportes PDF (600 x 150) |
| `tlania-logo-email.png` | logotipo para plantillas de correo (240 x 60) |

Los temas del framework llevan copias en `themes/*/images/tlania/`. Para reemplazar el arte,
sustituya los maestros SVG en `src/branding/` de tlania-release, ejecute `src/branding/render.sh`
(rsvg-convert e ImageMagick) y copie los archivos que usan los temas.

Estos recursos nunca incluyen logotipos de AlmaLinux OS (política de marcas de AlmaLinux) ni los
de los proyectos de los que deriva Tlania.
