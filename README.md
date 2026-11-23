# tlania-release

Paquetes de versión de Tlania, una distribución de central telefónica (PBX) basada en Issabel,
construida sobre Debian 13 "trixie" (amd64).

Tlania se distribuye con paquetes de Debian 13; Tlania no es Debian ni está respaldada por el
proyecto Debian.

## Paquetes

Un único paquete fuente nativo (`debian/`, formato `3.0 (native)`, versión `0.1.0~alpha2`, que
se ordena antes de la `0.1.0` final) genera cuatro paquetes binarios, todos `Architecture: all`:

| Paquete | Contenido |
|---|---|
| `tlania-archive-keyring` | La clave pública de firma del repositorio en `/usr/share/keyrings/tlania-archive-keyring.pgp` (OpenPGP binario, solo material público), para el campo `Signed-By`. Sin scripts de mantenimiento; no instala nada en `/etc/apt/trusted.gpg.d` |
| `tlania-release` | `/etc/tlania-release` (`Tlania 0.1.0 alpha`, generado a partir de la versión de `debian/changelog`), la fuente APT `/etc/apt/sources.list.d/tlania.sources` (deb822), la preferencia APT `/etc/apt/preferences.d/tlania`, el archivo de proveedor `/etc/dpkg/origins/tlania` (`Parent: Debian`), el aviso de la consola (`/etc/issue.d/tlania.issue`), el mensaje de entrada (`/etc/motd.d/tlania`) y la política de actualizaciones (ver abajo). `Depends: tlania-archive-keyring, ucf` |
| `tlania` | Metapaquete: instala la central completa (Asterisk 24 LTS de `tlania-asterisk`, todos los componentes de Tlania, `unattended-upgrades` y `needrestart`). Recomienda `roundcube`, `spamassassin` y `certbot`. No instala DAHDI (opcional). Lista de dependencias: `tests/expected-meta-depends.txt` |
| `tlania-branding` | Logotipos e imágenes de Tlania en `/usr/share/tlania/branding/`: logotipo (SVG y PNG, fondo claro y oscuro), símbolo (SVG y PNG de 32 a 512 px), indicador de carga, favicon, logotipo para reportes PDF y para plantillas de correo. Fuentes SVG y `render.sh` en `src/branding/` |

`tlania-release` **no** toca la identidad del sistema operativo: no instala ni desvía
`/etc/os-release`, `/etc/debian_version`, `/etc/issue`, `/etc/motd`, `/etc/dpkg/origins/default`
ni `/etc/apt/sources.list`. `dpkg-vendor --query Vendor` sigue devolviendo `Debian`; el sistema
operativo sigue siendo Debian 13 sin cambios.

## Canales

`/etc/apt/sources.list.d/tlania.sources` tiene tres estrofas, todas con
`URIs: https://tlaniapbx.github.io/tlania-repo/debian`, `Components: main` y
`Signed-By: /usr/share/keyrings/tlania-archive-keyring.pgp`:

| Estrofa (`Suites:`) | Tipo | Habilitada | Uso |
|---|---|---|---|
| `tlania-13-testing` | `deb` | sí | Canal de pruebas: la versión alfa 0.1.0 se publica solo aquí (D21) |
| `tlania-13` | `deb` | no | Canal estable: vacío hasta la primera versión que no sea alfa |
| `tlania-13-testing` | `deb-src` | no | Paquetes fuente |

Para cambiar de canal se edita `Enabled:` en la estrofa correspondiente (lo mismo que hace la
página de actualizaciones de la interfaz web). El archivo lo coloca `ucf` y no es un conffile de
dpkg: una actualización de `tlania-release` conserva los cambios locales sin preguntar, también
con `DEBIAN_FRONTEND=noninteractive`. `apt remove tlania-release` deja la fuente y la preferencia;
`apt purge tlania-release` las borra.

La preferencia `/etc/apt/preferences.d/tlania` da prioridad 600 al origen `Tlania` (por encima
del 500 de Debian, para que `tlania-asterisk` gane a cualquier candidato `asterisk`) y -1 a
`forky`, la siguiente versión de Debian, que Tlania 0.1.0 no admite.

## Política de actualizaciones

| Archivo | Efecto |
|---|---|
| `/etc/apt/apt.conf.d/52tlania-unattended-upgrades` | `unattended-upgrades` instala solo las actualizaciones de seguridad de Debian (`origin=Debian,codename=${distro_codename}-security,label=Debian-Security`), sin reinicio automático. Los paquetes de Tlania solo cambian cuando el administrador actualiza (interfaz web o `apt`). El `50unattended-upgrades` de Debian no se modifica |
| `/etc/needrestart/conf.d/50-tlania.conf` | `needrestart` reinicia los servicios afectados sin preguntar y nunca reinicia `asterisk.service` (cortaría las llamadas en curso); el `needrestart.conf` de Debian no se modifica |

La exclusión del kernel para sistemas con DAHDI (`/etc/apt/apt.conf.d/53tlania-dahdi-kernel`,
copia de referencia en `tests/fixtures/`) la instala el paquete `tlania-dahdi-dkms`, no
`tlania-release`: así existe exactamente cuando DAHDI está instalado.

## Clave de firma

    Tlania Release Signing Key (https://github.com/tlaniapbx/tlania-distro)
    Huella: A6D2 4829 7AB2 E6CE E70A  5C5E 755F C777 9BC9 9E1A
    Primaria RSA-4096 (solo certificación, vence 2031-11-20)
    Subclave de firma RSA-4096 F612 2142 67D8 87A1 4FCB  03FA 8FB5 7350 DD0C F4F7 (vence 2028-11-20)

La clave pública armada está en `src/tlania-archive-keyring.asc`; el paquete la convierte a
binario con `gpg --dearmor` al compilar. Las firmas de `InRelease` y `Release.gpg` son SHA-512
(apt 3.0 las verifica con `sqv`). La clave primaria se guarda fuera de línea; el procedimiento
de rotación está en `tlania-distro/docs/release/key-rotation.md`.

## Compilar y probar

Igual que la integración continua (`.github/workflows/deb13.yml`), en un contenedor `debian:13`
y sobre una copia (el script cambia el propietario del directorio padre y deja archivos de
compilación junto al repositorio):

    tmp=$(mktemp -d); cp -a . "$tmp/tlania-release"
    sudo docker run --rm -v "$tmp":/w -w /w/tlania-release debian:13 bash .github/ci/deb13.sh

Compila los paquetes con `dpkg-buildpackage`, ejecuta lintian (los errores fallan), instala los
paquetes y corre las pruebas de `tests/`; deja los `.deb`, el registro de compilación y el
informe de lintian en `ci-out/`.

| Prueba | Qué comprueba |
|---|---|
| `tests/deb_test.sh` | Contenido y permisos de cada `.deb` (`dpkg-deb -c`), identidad (D23), campos de la fuente deb822 y de la preferencia, huella y paquetes de la clave, dependencias del metapaquete, imágenes de `tlania-branding`. Con `TLANIA_SIGNED_FIXTURE=<dir>` verifica además con `sqv` un `InRelease` firmado con la clave real |
| `tests/apt_integration_test.sh` | Como root: instalación, `apt-get update` contra un repositorio `file:` firmado con una clave desechable, prioridades 600/-1, `dpkg-vendor`, reinstalación, cambio de canal que sobrevive a una actualización, `remove` y `purge` |
| `tests/update_policy_test.sh` | Como root: `apt-config dump`, `unattended-upgrade --dry-run -d` con y sin el archivo de DAHDI, `needrestart -b`, `remove` y `purge` |
| `tests/systemd/needrestart_effect.sh` | Fuera de la CI, en un contenedor `tlania/base:deb13` con systemd: un servicio con el binario reemplazado se reinicia solo y `asterisk.service` no (instrucciones en la cabecera del script) |

La línea RPM de AlmaLinux 10 (`tlania-release.spec`, `tlania.repo`) se conserva en la etiqueta
`el10-final`.

## Créditos y licencia

Tlania está basada en Issabel (y antes Elastix). Modernización y distribución Tlania:
Evert Daniel Romero Garrido. Licencia GPLv3 o posterior (`LICENSE`, `debian/copyright`); linaje
en `NOTICE`.
