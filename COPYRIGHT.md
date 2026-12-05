# Copyright

Este documento no constituye asesoría legal ni una certificación de cumplimiento legal. Los datos
provienen de `debian/copyright`, de `NOTICE`, de `README.md` y de `src/branding-README.md`; los
valores desconocidos se escriben `NOASSERTION`.

Tlania PBX es un proyecto independiente de código abierto basado en Issabel 5. Los avisos de
copyright originales se conservan sin cambios en cada archivo (el origen de este repositorio está
descrito en `docs/legal/PROVENANCE.md`). El titular del crédito de Tlania es Evert Daniel Romero
Garrido <tlaniapbx@gmail.com>; se registra solo para modificaciones propias verificadas o para
archivos originales, nunca para código de origen externo (*upstream*).

## Titulares por componente

| Componente | Dónde | Titular | Licencia | Origen |
|---|---|---|---|---|
| Herramientas de publicación, configuración de apt, empaquetado, pruebas, CI | este repositorio | 2026 Evert Daniel Romero Garrido; Issabel Foundation and contributors; PaloSanto Solutions S.A. (según la lista de `debian/copyright` «Files: *») | GPL-3.0-or-later | Original de Tlania |
| Arte de la marca (`src/branding/`: originales SVG y PNG/ICO generados; no incluye `render.sh`, que es GPL-3.0-or-later) | este repositorio | 2026 Evert Daniel Romero Garrido | CC-BY-SA-4.0 (decisión D-H del propietario; etiquetas SVG, `REUSE.toml`, `debian/copyright`) | Original de Tlania; no contiene el logotipo de ningún otro proyecto |
| `docs/images/*.webp` | este repositorio | 2026 Evert Daniel Romero Garrido | CC-BY-SA-4.0 (decisión D-D del propietario, `REUSE.toml`) | Original de Tlania |

## Original y trabajo de Tlania

- **Original:** todos los archivos son trabajo de Tlania; en este repositorio no se modifica ningún archivo heredado.
- Los avisos de copyright, los autores, los titulares y los avisos de licencia originales se conservan sin cambios; no se quitó ni se reemplazó ninguno.
- El crédito de Tlania se añade solo para modificaciones verificadas o archivos originales, nunca para código heredado.
- El texto de la cabecera de cada archivo determina su licencia; las etiquetas de `LICENSE`, `NOTICE`, `README.md` y `debian/copyright` no la sustituyen.
- Los componentes de terceros conservan sus propios titulares y licencias (ver `THIRD_PARTY.md`).

## Archivos sin licencia determinada

Los archivos sin cabecera de licencia se asignan en `REUSE.toml` a `LicenseRef-Tlania-Unresolved`:
la licencia no está determinada y ese marcador no concede ninguna licencia. El registro de casos
pendientes está en `reports/license-audit/unresolved-licenses.csv`, en el repositorio
[tlania-distro](https://github.com/tlaniapbx/tlania-distro).

El logotipo y el arte de `docs/images/` no tienen licencia ni autor documentados: el titular
declarado es Evert Daniel Romero Garrido y la licencia no está determinada.

La distribución Tlania deriva de Issabel (Issabel Foundation and contributors), que a su vez deriva
de Elastix (PaloSanto Solutions S.A.); issabelPBX deriva de FreePBX 2.x. El linaje se conserva en
`NOTICE`. En este repositorio no se almacena código de esos proyectos. El nombre y el logotipo de
Tlania, como marca, no están licenciados por la concesión de derechos de autor.
