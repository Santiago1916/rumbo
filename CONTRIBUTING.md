# Contribuir

Gracias por ayudar. Los reportes de prueba en relojes reales son lo más valioso ahora: mira [docs/QA.md](docs/QA.md).

## Flujo

1. Crea una rama desde `development`: `feat/…`, `fix/…`, `docs/…`.
2. Escribe la prueba junto al cambio y corre `make test`.
3. Abre el pull request hacia `development`. El CI debe pasar.
4. `development` pasa a `main` con otro pull request, tras la lista de QA para production.

## Convenciones

- Commits en inglés con [Conventional Commits](https://www.conventionalcommits.org), uno por tipo de cambio.
- Sin firmas ni atribuciones de herramientas de IA en commits, pull requests o comentarios.
- Código en inglés; textos de la app, comentarios y documentación en español.
- Un comentario explica el porqué, no lo que el código ya dice.
- En `watch/` no uses expresiones regulares: el motor del reloj no las admite. Cada pantalla compilada debe pesar menos
  de 48 KB.
- Si cambia lo que el reloj hace con los datos, actualiza `docs/PRIVACY.md` y sube `NOTICE` en `index.js`.

La planeación vive en `ops/`. El trabajo aprobado está en `ops/planning/BACKLOG.md`.
