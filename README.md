# Rumbo

[![CI](https://github.com/Santiago1916/rumbo/actions/workflows/ci.yml/badge.svg)](https://github.com/Santiago1916/rumbo/actions/workflows/ci.yml)

Navegación opensource en tu reloj Huawei desde el iPhone, con OpenStreetMap.

El iPhone calcula la ruta y sigue el GPS. El reloj muestra la próxima maniobra y un mapa parcial que gira contigo,
y vibra a 200 m y 50 m de cada giro.

> **Prototipo.** Todavía no se ha probado en un reloj real. El primer objetivo es el Huawei Watch GT 6 Pro.

Descarga [docs/preview.html](docs/preview.html) y ábrelo para ver la pantalla del reloj en un viaje por Cali.

## Empezar

Necesitas Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) y Node.js 24.

```bash
make test
```

```bash
make ios-project && open ios/Rumbo.xcodeproj
```

Sin el SDK de Huawei la app funciona con vista previa. Para conectar un reloj, sigue [docs/SETUP.md](docs/SETUP.md).

## Estructura

| Carpeta | Contenido |
|---|---|
| `core/` | Dominio (`RumboCore`) y cliente de OpenStreetMap (`RumboOSM`), en Swift |
| `ios/` | App de iPhone, en SwiftUI |
| `watch/` | App de reloj Huawei *lite wearable*, en JavaScript |
| `ops/` | Planeación con [Cauce](https://github.com/ingeniomaps/cauce) |

Más detalle: [arquitectura](docs/ARCHITECTURE.md) · [protocolo](docs/PROTOCOL.md) · [QA](docs/QA.md) ·
[contribuir](CONTRIBUTING.md)

## Límites actuales

- Usa servidores comunitarios que reciben origen, destino y búsquedas. Sirven para desarrollar, no para publicar.
- "Auto o moto" usa rutas de auto. No hay voz, tráfico ni modo sin conexión.

## Créditos

Datos © colaboradores de [OpenStreetMap](https://www.openstreetmap.org/copyright), bajo ODbL.
`watch/…/wearengine.js` es de Huawei, bajo Apache-2.0. Las notas de
[Arahin](https://github.com/rikurunico/arahin) y
[HuaSideload](https://github.com/burak4arslan/huawei-watch-sideload-ios) orientaron la app del reloj.

Rumbo se publica bajo licencia [MIT](LICENSE).
