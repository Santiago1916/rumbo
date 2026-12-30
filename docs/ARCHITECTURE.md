# Arquitectura

```text
        iPhone                                                    Reloj
┌───────────────────────────────────────────────┐        ┌──────────────────┐
│ UI ── Navigator ──┬── MapProvider ◄─ RumboOSM │        │ dibuja y vibra   │
│                   ├── LocationSource ◄─ GPS   │  JSON  │                  │
│                   └── WatchSender ─ WatchLink ┼───────►│ una app por marca│
│                                    ◄─ Huawei  │ ≤1 KB  │                  │
└───────────────────────────────────────────────┘        └──────────────────┘
          RumboCore: Route, RouteTracker, MapSketch, WatchFrame
```

## Reglas

- **`RumboCore` no conoce la red, la interfaz ni las marcas.** Recibe posiciones y devuelve cuadros.
- **`Navigator` depende de protocolos**, y por eso se prueba sin GPS, red ni reloj.
- **El reloj no decide.** El teléfono proyecta, recorta y prioriza; el reloj escala, dibuja y vibra. Su motor JS es
  lento y difícil de depurar, así que ahí va lo mínimo.
- **Un mensaje en vuelo a la vez.** Un cuadro nuevo reemplaza al que espera. Inicio y fin se reintentan.

## Cómo crece

| Para agregar | Se escribe | No se toca |
|---|---|---|
| Otra marca de reloj | Un `WatchLink` y una app que lea [el protocolo](PROTOCOL.md) | `RumboCore`, `Navigator` |
| Otro proveedor de mapas | Un `MapProvider` | Todo lo demás |
| Android | La app; el protocolo y la app del reloj se conservan | `watch/` |

## Ambientes

| | development | production |
|---|---|---|
| iPhone | `org.rumbo.ios.dev` | `org.rumbo.ios` |
| Reloj | `org.rumbo.watch.dev` | `org.rumbo.watch` |
| Esquema de Xcode | Rumbo Development | Rumbo Production |
| Simular recorrido | Sí | No |
| Rama | `development` | `main` |

Ambos se pueden instalar a la vez. Los valores viven en `ios/Config/*.xcconfig` y `watch/environments/*.json`; el
repositorio guarda siempre el reloj en development.
