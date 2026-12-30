# Organización — rumbo

Este archivo es el contexto estable de quien construye. Completar hechos; marcar lo desconocido como
`Por definir`. Una empresa, un equipo interno y un proyecto libre lo llenan distinto: lo que no aplica
se dice, no se inventa.

## De qué se trata

Rumbo es un proyecto opensource de navegación en relojes, que empieza por el Huawei Watch GT 6 Pro con iPhone.
Nació como alternativa abierta a G Navigation.

## A quién sirve

- Usuarios: personas con reloj Huawei e iPhone que se mueven en moto, auto, bici o a pie (supuesto)
- Quién decide que se use: cada persona
- Qué mejora para ellos: ven el próximo giro y el mapa en la muñeca, sin mirar el teléfono

## Cómo se sostiene

Venta, suscripción, donación, presupuesto interno, trabajo voluntario o una mezcla. Lo que corresponda:

- Origen de los recursos: trabajo voluntario (supuesto)
- Costos o restricciones relevantes: publicar exige servidores de mapas propios y cuentas de Apple y Huawei

## Objetivos actuales

Demostrar que la guía funciona en un GT 6 Pro real. Responsable: Santiago1916. Se nota cuando un viaje de 30 minutos
cumple los criterios de `docs/QA.md`. Horizonte: por definir.

## Estructura y derechos de decisión

| Área o rol | Responsable | Decide sobre | Debe consultar a |
|---|---|---|---|
| Producto y código | Santiago1916 | Alcance, publicación y merges | Por definir |

## Restricciones y compromisos

- Mercados y territorios: primeras pruebas en Cali, Colombia
- Regulación y privacidad: la ubicación sale del teléfono solo para buscar, calcular rutas y pedir calles cercanas
- Seguridad: las credenciales de Huawei y la firma nunca entran al repositorio
- Contratos o promesas vigentes: licencia MIT; atribución a OpenStreetMap (ODbL)
- Presupuesto: por definir

## Qué no se puede romper

No todo cuesta lo mismo cuando falla. Un defecto en un panel de reportes molesta; el mismo defecto en el
alta de un pedido o en el acceso detiene la operación entera. Sin esta tabla, una revisión trata los dos
cambios igual: o revisa todo con el rigor del peor caso, o revisa el peor caso con el rigor de lo demás.

Se llena con lo que hoy es cierto, no con lo que debería serlo. Una fila que no se puede completar se
deja en `Por definir`: que no se sepa dónde vive un flujo crítico ya es un hallazgo.

| Superficie | Qué se detiene si falla | A quién alcanza | Dónde vive |
|---|---|---|---|
| Seguimiento de la ruta | El aviso de giro llega tarde o no llega | Quien conduce | `core/Sources/RumboCore/RouteTracker.swift` |
| Envío al reloj | El reloj queda con una indicación vieja | Quien conduce | `ios/App/Watch/` |

## Fuentes de verdad

Enlazar CRM, analítica, investigación, documentación financiera y demás sistemas autorizados.
No copiar secretos ni credenciales aquí.
