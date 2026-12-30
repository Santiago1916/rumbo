# Este workspace

Lo que sólo sabe este proyecto: qué hay, contra qué se conecta y hasta dónde puede decidir solo un
runner. `AGENTS.md` gobierna el qué y el cuándo para cualquier proyecto; esto es lo que cambia entre
uno y otro, y por eso vive acá, donde Cauce no escribe: `upgrade` no lo toca nunca.

## Mapa real

- Producto: navegación en el reloj desde el iPhone. La vista general está en `README.md` y `docs/ARCHITECTURE.md`.
- Un solo repositorio: `core/` (Swift), `ios/` (SwiftUI) y `watch/` (JavaScript).
- Comandos: el `Makefile` de la raíz; `make help` los lista.
- No hay directorios legacy.

El mapa no debe duplicar documentación técnica: enlaza a la fuente de verdad de cada servicio.

## Integraciones y ambientes

R12 fija el trato con todo sistema externo: real y de producción mientras no se lo nombre como sandbox.
Las excepciones de este proyecto —y sólo ellas— van acá, nombrando el entorno concreto.

Las credenciales que cada integración necesita se nombran acá o en una acción humana de `planning/human/`, con
quién las carga y dónde: `check` avisa cuando el proyecto declara una variable que no aparece en
ninguno de los dos, porque una credencial sin dueño no rompe nada hasta el día del despliegue.

Los servidores comunitarios de OpenStreetMap (FOSSGIS, OpenFreeMap, Overpass y Photon) son de terceros: solo consultas de desarrollo,
sin carga ni pruebas automáticas en CI.

### Credenciales

Una fila por variable. El valor no va nunca acá: va dónde se carga y quién lo hace.

| Servicio | Variable | Para qué | Quién la carga y dónde |
|---|---|---|---|
| ios | `Huawei.plist` | Wear Engine | Santiago1916, en `ios/Config/`, ignorado por git |
| ios | `DEVELOPMENT_TEAM` | firmar la app | cada persona, en `ios/Config/Local.xcconfig` |
| watch | certificado y perfil `.p7b` | firmar la app del reloj | Santiago1916, en DevEco Studio |
<!-- | api | `PAYMENTS_TOKEN` | cobrar con el proveedor de pagos | quien opera la instancia, en `.env` | -->

## Guards propios

Los guards que este proyecto agregó al lado de los de Cauce, en `automatization/hooks/` y declarados en `guards` de
`ops.config.json`. Una fila por guard: qué frena y qué prueba lo sostiene, para que quien lo encuentre bloqueando sepa
de dónde salió.

| Guard | Qué frena | Prueba |
|---|---|---|
<!-- | `guard-acme-migraciones.sh` | una migración sin su reversa | `automatization/tests/migraciones.test.js` | -->

## Excepciones de autonomía

Los límites que rigen sin escribir nada están en `AGENTS.md`, y son los mismos para todo proyecto. Acá
va lo que este proyecto amplía o restringe, con su razón: un servicio donde el runner no puede tocar
migraciones, un repo donde sí puede commitear directo, un entorno de pruebas que es seguro escribir.

Lo que no se puede ampliar acá: promover trabajo propio, prometer fechas, inventar evidencia o exceder
la autoridad de un cargo. Eso no depende del proyecto.

### Límites

Una línea por límite, y cada una tiene que poder obedecerse sola: es lo que viaja al preámbulo de cada
agente, sin el párrafo que la rodea. El ejemplo va comentado a propósito — un ejemplo que se obedece es
peor que ninguno, así que descomentalo recién cuando sea tuyo de verdad.

- Nunca se agregan credenciales de Huawei, archivos de firma ni ubicaciones personales al repositorio.
- Un cambio en los mensajes actualiza `docs/PROTOCOL.md`, `core/` y `watch/` en el mismo pull request.

<!-- - En `api/` no se tocan migraciones sin aprobación de quien administra la base. -->

Fuera de esta lista también cuenta lo que arranque con «El runner», «Debe» o «Nunca», que es como estaba
escrito antes de que esta sección existiera. `ops check` avisa de cualquier párrafo que no entre por
ninguno de los dos caminos, porque un límite perdido no se ve: la lista sale más corta y se lee igual.
