---
epic: 001
title: Guía en un reloj real
status: open
service: watch
---

# Épica 001 — Guía en un reloj real

## Resultado

Una persona con un Huawei Watch GT 6 Pro y un iPhone completa un viaje mirando solo el reloj.

## Fuera de alcance

- Publicar en App Store o AppGallery.
- Voz, tráfico, modo sin conexión y otras marcas.

## Criterios

- **C1** — Al instalar el paquete de development, el GT 6 Pro abre la app y muestra la pantalla inicial.
- **C2** — Cuando el iPhone inicia una ruta, el reloj muestra la maniobra y el mapa en menos de 5 segundos.
- **C3** — Durante un viaje de 30 minutos, el reloj cumple los criterios de `docs/QA.md`.
- **C4** — Al perder la conexión por más de 15 segundos, el reloj avisa y se recupera solo cuando vuelve.

## Contexto relevante

- `docs/SETUP.md`, `docs/QA.md`, ADR 001 y `watch/entry/src/main/js/MainAbility/pages/index/index.js`.

## Historias

- [ ] **instalar-en-gt6-pro** (→ C1) — Firmar, instalar y ajustar la API compatible. _Aceptación: foto de la app abierta y versión de firmware._ (service: watch)
- [ ] **primer-mensaje** (→ C2) — Autorizar en Huawei Health y recibir una ruta simulada. _Aceptación: registro CSV con entregas `ok`._ (service: ios)
- [ ] **viaje-de-media-hora** (→ C3) — Hacer los dos viajes de QA. _Aceptación: tabla de criterios completa con los CSV._ (service: watch)
- [ ] **perdida-de-conexion** (→ C4) — Alejar el iPhone y volver. _Aceptación: el aviso aparece y la guía continúa._ (service: watch)

## Riesgos y decisiones humanas

- Instalar la app desde un iPhone no está confirmado en este modelo: `ops/planning/human/instalar-en-reloj.md`.
- La aprobación de Wear Engine: `ops/planning/human/cuenta-huawei.md`.
- El canvas del reloj agota la memoria: a otra app, unos miles de trazos le [reiniciaron un GT 6](https://github.com/ahmetkurtbm/pomodoro-odak).
  Rumbo guarda 160 como máximo y lo renueva cada 20 cuadros [supuesto: al renovarlo, el GT 6 Pro libera la memoria].
