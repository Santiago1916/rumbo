# QA

## Automático

`make test` y el CI de cada pull request cubren rutas, desvíos, mapa, tamaño de mensajes, reintentos, un viaje completo
con dobles de prueba y la lógica del reloj con un viaje grabado: aviso de privacidad, demostración, avisos y peso de la
pantalla. No cubren el motor JS del reloj, Bluetooth ni la batería.

`make validate` recorre seis viajes reales por Cali, en auto, bici y a pie, con 3, 10 y 20 m de ruido de GPS y con un giro
omitido. Falla si hay un falso desvío, una llegada falsa, un giro sin aviso o un mensaje demasiado grande. Usa servidores
comunitarios: córrelo antes de un cambio en `core/`, no en cada commit.

## Prueba en el reloj

Empieza por **Ver demostración**, que no necesita el iPhone. Dura un minuto: debe avisar dos veces antes de cada giro, con
dos vibraciones cortas, y dos veces en la llegada, con dos largas. Repítela tres veces: la app no debe cerrarse.

Con el esquema Rumbo Development haz dos viajes de 30 minutos en movimiento, con el iPhone bloqueado: uno con
**Mantener la pantalla encendida** y otro sin ella. No manipules el teléfono ni el reloj mientras conduces.

*Simular el recorrido* sirve en el escritorio, con la app abierta: iOS puede suspenderla al bloquear el teléfono.

| Criterio | Aprueba |
|---|---|
| Mensajes entregados | 95 % o más |
| Tiempo promedio | Menos de 1000 ms |
| Vibraciones | Ninguna perdida a 200 m y 50 m |
| App del reloj | No se cierra ni se congela |
| Batería del reloj | Anotar al empezar y al terminar |

Al terminar, comparte el registro CSV en un issue con el modelo y el firmware. El registro no contiene ubicaciones.

| Resultado | Significado |
|---|---|
| `ok` | Entregado |
| `200` / `201` | App no instalada / cerrada en el reloj |
| `206` | Falló el envío; suele ser la pantalla apagada o la app cerrada |
| `sin respuesta` / `sin reloj` | Pasaron 6 s / no hay conexión |

## Antes de pasar a production

- [ ] CI en verde y revisión hecha
- [ ] Viaje completo en un reloj real con esa versión
- [ ] Búsqueda, ruta, desvío, llegada y cancelación probados en un iPhone
- [ ] Sin conexión y sin permiso de ubicación, la app explica qué hacer
