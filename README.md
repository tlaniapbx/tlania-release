<p align="center">
  <img src="docs/images/tlania-logo.webp" alt="Logotipo oficial de Tlania: Tania junto al emblema de la T, la pirámide y la serpiente emplumada" width="360">
</p>

<h1 align="center">Tlania Release</h1>

<p align="center">
  <strong>La identidad de Tlania y la puerta a sus actualizaciones.</strong><br>
  Parte de <strong>Tlania</strong> · Basado en <strong>Issabel 5</strong> · Software libre<br>
  <strong>Versión 0.1.0-beta.1 (beta)</strong>
</p>

> **Versión beta.** Tlania funciona de punta a punta y las funciones de la versión 0.1.0 ya están
> definidas, pero sigue en pruebas y corrección de errores: todavía puede cambiar y tener errores.
> Recomendamos probarla en equipos de prueba y no en una central que esté dando servicio. Los
> comentarios y reportes de errores son bienvenidos.

<p align="center">
  <img src="docs/images/cenefa-greca-escalonada-01.webp" alt="" width="820">
</p>

## ¿Qué es?

**Tlania Release** reúne los paquetes que hacen de un Debian 13 un sistema Tlania: la versión,
la imagen de la marca, la fuente de actualizaciones firmada y el paquete que instala la central
completa de una sola vez.

## ¿Qué incluye?

- **El paquete `tlania`:** instala la central completa (Asterisk 24 LTS y todos los componentes
  de Tlania).
- **Actualizaciones firmadas:** la fuente de paquetes de Tlania con su clave de firma, con un
  canal de pruebas y un canal estable.
- **Política de actualizaciones prudente:** el sistema instala solo las actualizaciones de
  seguridad de Debian por su cuenta; los paquetes de Tlania cambian cuando el administrador lo
  decide, y la telefonía nunca se reinicia sola (no se cortan llamadas).
- **La imagen de Tlania:** logotipos, símbolo, favicon y el aviso de bienvenida de la consola.

## Dentro de Tlania

Se instala con cualquier sistema Tlania. Desde la consola web se cambia de canal (pruebas o
estable) y se aplican las actualizaciones. El sistema operativo sigue siendo Debian 13 sin
cambios.

Como todo Tlania, habla español de México de serie: los mensajes de voz que escuchan quienes
llaman los pone **Tania**, la mascota del proyecto (ver [tlania-sounds-es-mx](https://github.com/tlaniapbx/tlania-sounds-es-mx)).

## Cómo obtenerlo

Viene incluido en Tlania. Se instala con la **imagen de instalación (ISO)** o con la
**instalación por red** sobre un Debian 13 recién instalado; las instrucciones, descargas y el
manual del usuario están en [tlania-distro](https://github.com/tlaniapbx/tlania-distro). Una vez instalado se administra desde el
navegador y se mantiene al día con las actualizaciones del sistema.

## Sobre qué funciona

Tlania usa una base moderna y con soporte a largo plazo: **Debian 13**, **Asterisk 24 LTS**,
**PHP 8.4** y **MariaDB**.

Tlania sigue [Versionado Semántico](https://semver.org/lang/es/): la versión actual es una
versión alfa y **1.0.0** será la primera versión estable. Los detalles están en el README de
[tlania-distro](https://github.com/tlaniapbx/tlania-distro#versiones).

## El proyecto Tlania

Tlania Release es una de las piezas del proyecto, que vive en
[github.com/tlaniapbx](https://github.com/tlaniapbx): la consola web
([tlaniaPBX](https://github.com/tlaniapbx/tlaniaPBX)), los módulos (reportes, seguridad, correo,
sistema y más), el motor de telefonía, las voces de Tania y la distribución completa con su
instalador y su manual ([tlania-distro](https://github.com/tlaniapbx/tlania-distro)).

**Para desarrolladores:** la guía para contribuir está en [CONTRIBUTING.md](CONTRIBUTING.md).

## Licencia

GPL-3.0 o posterior (`LICENSE`, `debian/copyright`); linaje en `NOTICE`. Tlania está basada en
Issabel 5 (y antes Elastix).

Tlania se distribuye con paquetes de Debian 13; Tlania no es Debian ni está respaldada por el
proyecto Debian.

## Aviso sobre terceros

Todos los nombres de productos y empresas son marcas comerciales™ o marcas registradas® de sus
respectivos titulares; su uso no implica afiliación ni respaldo. ASTERISK y DAHDI son marcas
registradas de Digium, Inc.

## Créditos

Tlania está basada en [Issabel 5](https://www.issabel.org/) y es software de código abierto.
Este repositorio conserva las licencias y los avisos de copyright del software original.

Tlania es desarrollada por **Evert Daniel Romero Garrido**
([tlaniapbx@gmail.com](mailto:tlaniapbx@gmail.com)).

Para agilizar su construcción, el proyecto se apoyó en **Claude Opus 5.5** a través de
**Claude Code**, como asistente en: la actualización del código, la adaptación a la plataforma
actual, el empaquetado, las pruebas automáticas, la revisión de seguridad, el instalador, la
migración desde Issabel 5 y la documentación.
