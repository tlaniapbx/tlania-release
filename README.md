# tlania-release

Paquetes de versión de Tlania, una distribución de central telefónica (PBX) basada en Issabel,
construida para AlmaLinux OS 10.

Tlania se distribuye con paquetes de AlmaLinux OS 10; Tlania no es AlmaLinux OS ni está
respaldada por la AlmaLinux OS Foundation.

## Paquetes

| Paquete | Contenido |
|---|---|
| `tlania-release` | `/etc/tlania-release` (`Tlania 0.1.0 alpha`), los repositorios dnf de Tlania (`/etc/yum.repos.d/tlania.repo`), la clave pública de firma (`/etc/pki/rpm-gpg/RPM-GPG-KEY-Tlania`), la variable dnf `tlaniarelease`, el aviso de la consola (`/etc/issue.d/tlania.issue`) y el mensaje de entrada (`/etc/motd.d/tlania`). `Requires: epel-release` |
| `tlania` | Metapaquete: instala la central completa (Asterisk 24 LTS de `tlania-asterisk` y todos los componentes de Tlania) |
| `tlania-branding` | Logotipos e imágenes de Tlania en `/usr/share/tlania/branding/`: logotipo (SVG y PNG, fondo claro y oscuro), símbolo (SVG y PNG de 32 a 512 px), indicador de carga, favicon, logotipo para reportes PDF y para plantillas de correo. Fuentes SVG y `render.sh` en `src/branding/` |

`tlania-release` **no** reemplaza a `almalinux-release`: no tiene `Provides: system-release`
ni `redhat-release` y no modifica `/etc/os-release`. El sistema operativo sigue siendo
AlmaLinux OS 10 sin cambios. Tampoco instala Remi: en instalaciones nuevas PHP 8.4 viene de
AppStream (paquetes `php8.4-*`).

## Repositorios

| Repositorio | Habilitado | URL |
|---|---|---|
| `tlania` | sí | `https://tlaniapbx.github.io/tlania-repo/el10/$basearch/` |
| `tlania-source` | no | `https://tlaniapbx.github.io/tlania-repo/el10/SRPMS/` |
| `tlania-testing` | no | `https://tlaniapbx.github.io/tlania-repo/el10/testing/$basearch/` |

Todos con `gpgcheck=1` y `repo_gpgcheck=1`: se verifican la firma de cada paquete y la de
`repomd.xml`.

## Clave de firma

    Tlania Release Signing Key (https://github.com/tlaniapbx/tlania-distro)
    Huella: A6D2 4829 7AB2 E6CE E70A  5C5E 755F C777 9BC9 9E1A
    Primaria RSA-4096 (solo certificación, vence 2031-11-20)
    Subclave de firma RSA-4096 F612 2142 67D8 87A1 4FCB  03FA 8FB5 7350 DD0C F4F7 (vence 2028-11-20)

La clave primaria se guarda fuera de línea; el procedimiento de rotación está en
`tlania-distro/docs/release/key-rotation.md`.

## Compilar y probar

    sudo docker run --rm -v "$PWD":/src -w /src almalinux:10 bash .github/ci/build.sh

Deja los RPM, el registro de compilación y el informe de rpmlint en `ci-out/`, y ejecuta
`tests/rpm_test.sh` (proveedores, archivos, contenido del repositorio, huella de la clave y
lista de dependencias del metapaquete).

## Créditos y licencia

Tlania está basada en Issabel (y antes Elastix). Modernización y distribución Tlania:
Evert Daniel Romero Garrido. Licencia GPLv3 o posterior (`LICENSE`); linaje en `NOTICE`.
