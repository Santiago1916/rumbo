# Dominios y lenguaje — rumbo

Un término que significa dos cosas produce código que compila, pruebas que pasan y un sistema que
falla. Quien lo lee no pregunta cuál de las dos era: elige una y sigue. Acá se fija cuál, y sobre todo
de qué se distingue — un término solo casi nunca se malinterpreta; el que se confunde es el que tiene
un vecino parecido.

Se llena con lo que el equipo ya discute, no con un diccionario completo: entra la palabra que alguien
tuvo que aclarar alguna vez.

## Glosario

| Término | Qué es acá | No confundir con | Dónde vive |
|---|---|---|---|
| Cuadro | Mensaje con la maniobra y el mapa de un instante. | Señal: inicio o fin del viaje, que no se descarta. | `RumboCore/WatchFrame.swift` |
| Maniobra | Giro que merece aviso. | Paso de OSRM: incluye cambios de nombre que no se avisan. | `RumboCore/Route.swift` |
| Desvío | Cuatro lecturas seguidas fuera de la ruta. | Lectura imprecisa del GPS, que se ignora. | `RumboCore/RouteTracker.swift` |

## Palabras que no usamos

Sinónimos que circulan y no son el término. Existe para que un texto nuevo no reintroduzca la ambigüedad
que esta tabla resolvió.

| Se dice | En vez de |
|---|---|
| cuadro | frame o paquete, en textos en español |

## Dominios

Un dominio agrupa términos que cambian juntos y tiene alguien que decide sobre ellos.

| Dominio | Qué decide | Responsable | Servicios |
|---|---|---|---|
| Navegación | Ruta, avance y desvíos | Santiago1916 | `core/`, `ios/` |
| Reloj | Protocolo, dibujo y vibración | Santiago1916 | `watch/`, `ios/App/Watch/` |
