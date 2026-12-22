<img src="logo.svg" alt="" width="120">

# RuxOS

**El kernel de Linux, con un sistema propio y blindado en Rust.** Versión de prueba.

- **De Linux:** el kernel, sin modificar.
- **Nuestro, en Rust:** el cargador, el escritorio, la red, el disco cifrado, el aislamiento de programas y las actualizaciones firmadas. No parte de Ubuntu, Debian ni otra distribución.
- **Cada programa corre encerrado:** sin red y sin ver tus archivos, salvo los que tú le das.

## Descargar

[**RuxOS 0.9.1**](https://github.com/ulopez293/RuxOS/releases/tag/v0.9.1): imagen para USB, PC de 64 bits con UEFI y Secure Boot desactivado. Solo se ha probado en máquina virtual. Cómo grabarla y qué falta: [página web](https://ulopez293.github.io/RuxOS/).

## Licencias

El código de RuxOS no es público. El kernel de Linux (GPL-2.0), e2fsprogs, util-linux y libnl sí lo son: su código exacto está en cada versión, en los archivos `fuentes-*`. El resto de licencias, en `LICENCIAS-TERCEROS.txt`.

## Versiones anteriores

Hasta la [v0.8.0](https://github.com/ulopez293/RuxOS/releases/tag/v0.8.0), RuxOS tenía un kernel propio escrito desde cero. Ese proyecto está archivado.

Este repositorio contiene la página web y las versiones descargables. Las fuentes Space Grotesk y JetBrains Mono se distribuyen bajo la licencia SIL Open Font License (ver `fuentes/`). Linux® es una marca registrada de Linus Torvalds.
