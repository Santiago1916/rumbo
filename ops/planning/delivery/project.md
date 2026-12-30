# Aplicación de delivery a rumbo

> Este archivo describe realidad comprobada. La guía restante expresa un camino recomendado, no estado actual.

## Perfil

- Tipo de entrega: app de iPhone y app de reloj, opensource.
- Repositorios o componentes liberables: `ios/` y `watch/`, en este repositorio.
- Artefacto de cada componente: `.ipa` y paquete firmado para lite wearable.
- Política de ramas y merge vigente: `CONTRIBUTING.md`.
- Ambientes existentes: development y production, como configuraciones de compilación (`docs/ARCHITECTURE.md`).
- Autoridad para release, deploy y rollback: Santiago1916.

## Estado actual

El CI está en `.github/workflows/ci.yml`. No hay publicación en ninguna tienda, observabilidad ni rollback ejercitado.

## Camino adoptado

`development` integra y `main` contiene lo aprobado para production. Production todavía no se distribuye.

## Siguiente incremento

Un viaje completo en un GT 6 Pro real.

## Deuda contra el objetivo

- Production usa servidores comunitarios. No se puede publicar hasta tener servidores propios o contratados.
