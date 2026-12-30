# ADR-002 — Separar ambientes por compilación

**Estado:** Aceptado
**Fecha:** 2026-12-29
**Responsable:** Santiago1916
**Reemplaza:** ninguna

## Contexto

Hace falta probar sin afectar a quien use la versión publicada. No hay servidor propio: lo que cambia entre ambientes
son identificadores, credenciales, servicios de mapas y herramientas de prueba.

## Decisión

**Development y production son dos compilaciones con identificadores distintos, que conviven en el mismo iPhone y reloj.**
Los valores viven en `ios/Config/*.xcconfig` y `watch/environments/*.json`. La rama `development` integra y `main`
corresponde a production.

## Alternativas consideradas

- **Un interruptor dentro de la app:** una persona usuaria podría terminar en development.
- **Agregar staging:** no hay nada que desplegar todavía.

## Consecuencias

**Ganamos:**

- Nada de development llega a production, tampoco la simulación.

**Costos que aceptamos:**

- Dos registros en AppGallery Connect, cada uno con su aprobación de Wear Engine.

## Estado de implementación

Construido. Los servicios de mapas de production siguen siendo los comunitarios hasta contar con propios.
