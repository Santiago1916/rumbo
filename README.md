# Rumbo

[![CI](https://github.com/Santiago1916/rumbo/actions/workflows/ci.yml/badge.svg)](https://github.com/Santiago1916/rumbo/actions/workflows/ci.yml)

Navegación opensource en tu reloj Huawei desde el iPhone, con OpenStreetMap.

El iPhone calcula la ruta y sigue el GPS. El reloj muestra la próxima maniobra y un mapa parcial que gira contigo,
y vibra a 200 m y 50 m de cada giro.

> **Prototipo.** Todavía no se ha probado en un reloj real. El primer objetivo es el Huawei Watch GT 6 Pro.

El reloj trae un viaje de demostración de un minuto, que funciona sin el teléfono.

## Así se ve

Simulaciones con rutas reales de Cali. La imagen la dibuja el mismo código que corre en el reloj.

| De día | De noche | Con tus colores |
|:---:|:---:|:---:|
| ![Con el mapa claro, el reloj muestra la distancia al giro y vibra al acercarse](docs/media/giro-dia.gif) | ![El mismo recorrido con el mapa oscuro](docs/media/giro-noche.gif) | ![El mismo recorrido con ruta rosada y fondo morado](docs/media/giro-colores.gif) |
| **Recalcula si te pasas** | **Anuncia giros seguidos** | **Avisa al llegar** |
| ![El conductor omite un giro y el reloj muestra una ruta nueva](docs/media/desvio.gif) | ![El reloj anuncia un giro y el que viene justo después](docs/media/giros-seguidos.gif) | ![El reloj muestra el destino y vibra al llegar](docs/media/llegada.gif) |

El borde amarillo indica que el reloj vibra. El mapa cambia solo entre día y noche según el sol.
En **Personalizar**, en el iPhone, eliges los colores, el zoom y si la pantalla queda encendida.

Para ver el viaje completo, descarga
[docs/preview.html](docs/preview.html) y ábrelo en tu navegador.

## Cómo funciona

```mermaid
flowchart LR
    osm[OpenStreetMap] -- ruta y calles --> phone[iPhone]
    gps[GPS] -- posición --> phone
    phone -- "maniobra y mapa, cada 2 s" --> watch[Reloj Huawei]
    watch -- vibra y dibuja --> you[Tú]
```

1. Eliges el destino en el iPhone y guardas el teléfono.
2. El iPhone calcula la ruta, sigue tu posición y recalcula si te desvías.
3. El reloj recibe cada cuadro por Bluetooth, sin internet propio.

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
[privacidad](docs/PRIVACY.md) · [contribuir](CONTRIBUTING.md)

## Límites actuales

- Las rutas y búsquedas usan servidores comunitarios, que reciben origen, destino y texto buscado. Sirven para desarrollar,
  no para publicar.
- Las calles vienen de [OpenFreeMap](https://openfreemap.org), gratuito y sin garantía de servicio. Si falla, se usa Overpass.
- "Auto o moto" usa rutas de auto. No hay voz ni modo sin conexión.
- La hora de llegada no cuenta el tráfico, porque OpenStreetMap no lo tiene. **Ver tráfico** abre el destino en Waze o
  Apple Maps, que lo reciben solo si pulsas ese botón.

## Créditos

[OpenFreeMap](https://openfreemap.org) [© OpenMapTiles](https://www.openmaptiles.org/) Datos de
[OpenStreetMap](https://www.openstreetmap.org/copyright), bajo ODbL.
`watch/…/wearengine.js` es de Huawei, bajo Apache-2.0. Las notas de
[Arahin](https://github.com/rikurunico/arahin) y
[HuaSideload](https://github.com/burak4arslan/huawei-watch-sideload-ios) orientaron la app del reloj.

Rumbo se publica bajo licencia [MIT](LICENSE).
