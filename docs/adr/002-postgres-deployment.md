# ADR-002: PostgreSQL con Deployment y strategy Recreate

## Contexto
La base de datos necesita guardar los datos aunque el pod se reinicie.
Es un laboratorio local con una sola réplica de PostgreSQL.

## Decisión
Usar un Deployment con 1 réplica, `strategy: Recreate` y un PVC de 1Gi (local-path).

## Alternativas
- **StatefulSet**: lo propio para bases de datos con varias réplicas e identidad fija. Es más complejo de lo que necesita una sola réplica.
- **Sin PVC**: los datos se perderían al borrar el pod.

## Consecuencias
- `Recreate` apaga el pod viejo antes de arrancar el nuevo, así dos PostgreSQL no usan el mismo disco a la vez.
- Durante una actualización hay unos segundos sin base de datos (aceptable en un laboratorio).
- En producción se usaría un StatefulSet o un servicio gestionado (por ejemplo, Amazon RDS).
