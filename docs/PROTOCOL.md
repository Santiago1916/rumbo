# Protocolo teléfono → reloj

JSON en UTF-8 sobre Wear Engine P2P, un mensaje por cuadro y como máximo 960 bytes (el límite de Huawei es 1 KB).
Un reloj de otra marca solo necesita recibir estos tres mensajes.

| `k` | Cuándo | Campos |
|---|---|---|
| `s` | Empieza el viaje | |
| `f` | Cada 2 s aprox. | ver abajo |
| `x` | Termina el viaje | `a`: 1 = llegó, `n`: cuadros generados |

## Cuadro `f`

| Campo | Contenido |
|---|---|
| `q` | Número de secuencia; vuelve a 0 en cada viaje |
| `o` | 1 = mantener la pantalla encendida |
| `l` | 1 = fondo claro, así que el texto va oscuro; 0 = al revés |
| `c` | Colores del mapa, 6 dígitos hexadecimales cada uno: ruta, calles y fondo |
| `i` | Número de la maniobra en el viaje. No se repite al recalcular la ruta |
| `d` | Maniobra: `L` `R` giro, `l` `r` leve, `h` `j` cerrado (izquierda, derecha), `U` retorno, `O` rotonda, `D` destino |
| `m` | Metros hasta la maniobra |
| `s` | Calle o destino, hasta 28 caracteres; vacío si la calle no tiene nombre |
| `x` | Salida de la rotonda, 0 si no aplica |
| `t` | Maniobra siguiente si está a 60 m o menos de esta; vacío si no |
| `e` | Hora de llegada, en 24 horas |
| `r` | Metros restantes |
| `p` | Líneas de la ruta |
| `w` | Líneas de calles cercanas, de la más próxima a la más lejana |

Cada línea es `[x1,y1,x2,y2,…]` en una cuadrícula de 0 a 100, girada con el rumbo hacia arriba.
El usuario está siempre en (50, 70). El reloj solo escala y dibuja.

El reloj avisa una vez por maniobra (`i`) y distancia. Puede perder cualquier mensaje: cada cuadro basta para mostrar la
guía, y tras 60 s de silencio deja de mantener la pantalla encendida.

`n` cuenta los cuadros generados. El teléfono descarta los que quedan viejos mientras espera al reloj,
así que recibir menos que `n` no indica por sí solo un fallo: compara con "Entregados" en el iPhone.
