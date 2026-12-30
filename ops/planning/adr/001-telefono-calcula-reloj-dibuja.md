# ADR-001 — Calcular en el teléfono y dibujar en el reloj

**Estado:** Aceptado
**Fecha:** 2026-12-29
**Responsable:** Santiago1916
**Reemplaza:** ninguna

## Contexto

Los relojes *lite wearable* no tienen SDK de mapas ni rotan imágenes
[fuente: https://github.com/Rei2020GitHub/LiteWearableMapDemo], y Wear Engine limita cada mensaje a 1 KB
[fuente: https://developer.huawei.com/consumer/en/doc/connectivity-Guides/phone-send-message-ios-0000001875158886].
El proyecto quiere sumar otras marcas.

## Decisión

**El teléfono calcula la ruta, proyecta el mapa y envía líneas ya giradas; el reloj solo escala, dibuja y vibra.**
Cada cuadro es independiente y cabe en un mensaje. El protocolo es común a todas las marcas.

## Alternativas consideradas

- **Enviar imágenes del mapa:** el SDK de iOS no transfiere archivos y una imagen no cabe en 1 KB.
- **Navegar en el reloj:** exige rutas y mapas en un motor muy limitado, y repetirlo por marca.
- **Leer las notificaciones de Google Maps:** iOS no lo permite.

## Consecuencias

**Ganamos:**

- Una marca nueva solo implementa el protocolo.
- Perder un cuadro no importa: el siguiente lo reemplaza.

**Costos que aceptamos:**

- El reloj depende del teléfono y de la conexión Bluetooth.
- En zonas densas se omiten las calles más lejanas.

## Estado de implementación

Construido y probado con dobles de prueba. Falta comprobar en un reloj real la fluidez, la memoria y la batería.
