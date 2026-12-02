# Procedencia - tlania-release

Este documento no constituye asesoría legal. Registra de dónde proviene `tlania-release` para poder
rastrear la cadena de licencias. Los valores desconocidos se escriben `NOASSERTION`; ninguno se
supone.

| Dato | Valor | Evidencia |
|---|---|---|
| Repositorio de Tlania | https://github.com/tlaniapbx/tlania-release | `git remote -v`: `official` |
| Proyecto original (upstream) | Ninguno: son herramientas de publicación originales de Tlania (fuentes de apt, preferencias, marca, empaquetado del llavero); no es una bifurcación de un repositorio de IssabelFoundation | No existe ningún remoto `upstream` |
| Rama del upstream | NOASSERTION | NOASSERTION; no se puede obtener sin conexión |
| Commit del punto de bifurcación | NOASSERTION | El historial se reescribió una vez con filter-repo; no aplica |
| Primer commit local | 2026-11-21 | `git log --reverse` |
| Licencia original (por evidencia) | GPL-3.0-or-later | `debian/copyright`, `README.md`, `src/branding-README.md`, etiquetas SVG |
| Linaje de la distribución Tlania | Issabel 5, derivado de Elastix | `NOTICE` |

## Cambios de Tlania

Todo el repositorio es trabajo de Tlania; el arte de la marca está dibujado como trazos SVG (sin fuente incrustada) y los PNG/ICO se generan con `src/branding/render.sh`.

## Notas

La cadena de origen es Elastix (PaloSanto Solutions S.A.), luego Issabel y luego Tlania PBX. Las
licencias sin determinar se registran en `reports/license-audit/unresolved-licenses.csv` del
repositorio [tlania-distro](https://github.com/tlaniapbx/tlania-distro); los archivos asignados a
`LicenseRef-Tlania-Unresolved` en `REUSE.toml` forman parte de ese registro. Evidencia y puntos
abiertos: `COPYRIGHT.md`, `REUSE.toml`, `NOTICE` y `THIRD_PARTY.md`.
