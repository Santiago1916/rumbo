# Política de privacidad de Rumbo

Última actualización: 31 de diciembre de 2026.

Rumbo es una app gratuita y de código abierto. No tiene cuentas, publicidad ni estadísticas de uso, y el proyecto no
tiene servidores propios: quien lo mantiene no recibe tus datos.

## En el reloj

- Recibe de tu teléfono, por Bluetooth y a través de Huawei Health, la maniobra, el mapa cercano, la calle, la hora de
  llegada y la distancia que falta. Los usa para dibujar y vibrar, y los olvida al cerrar la app.
- Solo guarda que aceptaste el aviso de privacidad.
- No usa el GPS del reloj, tus datos de salud, tus contactos ni internet.
- La demostración viene dentro de la app: no usa tu ubicación ni se conecta con el teléfono.

## En el teléfono

- **Ubicación.** Calcula la ruta y te ubica en ella. Durante un viaje la sigue usando con la pantalla bloqueada, y deja de
  hacerlo al terminar. No guarda un historial de lugares ni de viajes.
- **Ajustes.** Guarda en el teléfono los colores, el zoom y las opciones que elijas.
- **Registro de mensajes.** Anota la hora, la demora, el resultado y el tamaño de cada envío al reloj, sin ubicaciones. Se
  borra al empezar otro viaje o cerrar la app, y solo sale del teléfono si tú lo compartes.

## Qué se envía por internet

Para calcular la ruta y dibujar el mapa, el teléfono consulta servicios de otras personas. Como cualquier sitio web, todos
ven tu dirección IP.

| Servicio | Recibe | Para |
|---|---|---|
| [routing.openstreetmap.de](https://routing.openstreetmap.de/about.html) | Origen, destino y, si te desvías, tu posición y rumbo | Calcular la ruta |
| [Photon](https://photon.komoot.io) | El texto que buscas y tu posición aproximada, a 1 km | Buscar destinos |
| [OpenFreeMap](https://openfreemap.org/privacy/) | Las zonas del mapa por donde pasa la ruta | Dibujar las calles |
| Overpass (`overpass-api.de`) | Puntos de la ruta, solo si OpenFreeMap falla | Dibujar las calles |

- **Huawei Health** lleva los mensajes al reloj con tu autorización, bajo la
  [política de Huawei](https://www.huawei.com/en/privacy-policy). Puedes quitarla desde esa app.
- **Waze o Apple Maps** reciben el destino solo si pulsas **Ver tráfico** y eliges una de ellas.

Rumbo no vende tus datos ni los usa para otra cosa.

## Tus derechos

- **Borrar lo guardado:** elimina la app del teléfono y del reloj.
- **Dejar de compartir la ubicación:** quita el permiso en los ajustes del teléfono. Sin él, Rumbo no puede guiarte.
- **Consultar, corregir o borrar lo que tenga un servicio externo:** pídeselo a ese servicio. Rumbo no tiene copia.

## Cambios y contacto

Si cambia lo que hace el reloj con tus datos, la app vuelve a mostrar el aviso. El
[historial](https://github.com/Santiago1916/rumbo/commits/main/docs/PRIVACY.md) muestra cada versión de este documento.

Para preguntas, abre un [issue](https://github.com/Santiago1916/rumbo/issues). Son públicos: no escribas datos personales.
