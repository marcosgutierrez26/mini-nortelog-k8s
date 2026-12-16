# mini-nortelog-k8s

[![CI](https://github.com/marcosgutierrez26/mini-nortelog-k8s/actions/workflows/ci.yml/badge.svg)](https://github.com/marcosgutierrez26/mini-nortelog-k8s/actions/workflows/ci.yml)

> **Summary (EN):** Local Kubernetes lab with k3d (1 server + 2 agents) running NorteLog's services:
> an nginx website, a shipment-tracking service, PostgreSQL with persistent storage and Adminer,
> all behind a Traefik Ingress. Built and tested with `make` and a GitHub Actions pipeline.

## 1. Descripción

NorteLog es una empresa ficticia de logística. Este repositorio despliega una versión reducida
de sus servicios en un clúster Kubernetes local, definido como código y reproducible con un solo comando.

| Servicio | Imagen | Réplicas | Dirección |
|----------|--------|----------|-----------|
| Web corporativa | `nginx:1.30.6-alpine` | 2 | http://web.nortelog.localhost:8080 |
| Seguimiento de envíos | `traefik/whoami:v1.12.0` | 3 | http://envios.nortelog.localhost:8080 |
| Base de datos | `postgres:18.7-alpine` | 1 | Solo interna: `postgres:5432` |
| Adminer | `adminer:6.3.2-standalone` | 1 | http://adminer.nortelog.localhost:8080 |

## 2. Arquitectura

**Nivel 1. Infraestructura:** k3d crea los nodos como contenedores de Docker dentro de WSL2.

```mermaid
flowchart LR
  PC["Navegador / curl<br/>localhost:8080"] --> LB["k3d-serverlb<br/>8080 → 80"]
  subgraph Docker["Docker Desktop (WSL2)"]
    LB --> S0["server-0<br/>control plane"]
    LB --> A0["agent-0"]
    LB --> A1["agent-1"]
  end
```

**Nivel 2. Aplicaciones:** todo vive en el namespace `mini-nortelog`.

```mermaid
flowchart LR
  T["Ingress Traefik"] -->|web.nortelog.localhost| SW["Service web"] --> DW["web x2<br/>nginx + ConfigMap"]
  T -->|envios.nortelog.localhost| SE["Service envios"] --> DE["envios x3<br/>whoami + sondas"]
  T -->|adminer.nortelog.localhost| SA["Service adminer"] --> DA["adminer x1"]
  DA -->|postgres:5432| SP["Service postgres"] --> DP["postgres x1<br/>Recreate + sondas"]
  SEC[("Secret<br/>postgres-secret")] -.-> DP
  DP --- PVC[("PVC 1Gi<br/>local-path")]
```

## 3. Requisitos

| Herramienta | Versión probada |
|-------------|-----------------|
| Windows 11 + WSL2 (Ubuntu) | 26.04.1 LTS |
| Docker Desktop / Engine | 4.94.0 / 29.8.2 |
| k3d | 5.9.0 |
| K3s (imagen fijada) | v1.37.2-k3s1 |
| kubectl | 1.37.2 |
| GNU Make | 4.4.1 |

## 4. Puesta en marcha

```bash
git clone git@github.com:marcosgutierrez26/mini-nortelog-k8s.git
cd mini-nortelog-k8s
cp .env.example .env        # cambia la contraseña antes de seguir
make cluster images secret deploy test
```

En unos 2-3 minutos el clúster está creado, desplegado y probado. El paso a paso completo,
con la solución de problemas, está en el [runbook RB-01](runbooks/RB-01-despliegue-desde-cero.md).

## 5. Acceso a los servicios

- Web: http://web.nortelog.localhost:8080
- Envíos: http://envios.nortelog.localhost:8080
- Adminer: http://adminer.nortelog.localhost:8080
  (motor **PostgreSQL**, servidor `postgres`, usuario y contraseña del `.env`)

Los navegadores envían `*.localhost` al propio equipo, así que no hace falta tocar el fichero hosts.

## 6. Objetivos del Makefile

| Objetivo | Qué hace |
|----------|----------|
| `make cluster` | Crea el clúster desde `k3d/cluster.yaml` |
| `make images` | Descarga las 4 imágenes y las importa en los nodos |
| `make secret` | Crea o actualiza el Secret desde `.env` |
| `make deploy` | Aplica `k8s/` y espera a las aplicaciones y a Traefik |
| `make test` | Prueba web, envíos y Adminer por el Ingress, y PostgreSQL con `pg_isready` |
| `make stop` / `make start` | Para y arranca el clúster sin perder nada |
| `make destroy` | Borra el clúster (y sus datos) |

## 7. Integración continua

`.github/workflows/ci.yml` se ejecuta en cada push y Pull Request:

1. **validar:** yamllint, kubeconform (`kubectl kustomize k8s/`) y gitleaks.
2. **desplegar:** crea un clúster k3d limpio, ejecuta `make secret deploy test` con `.env.example` y lo borra.

`main` está protegida: solo se fusiona por Pull Request y con los dos trabajos en verde.

## 8. Pruebas

Las 7 pruebas (autorreparación, reparto, escalado, rollback, caída de nodo, persistencia
y reconstrucción) están documentadas en [docs/pruebas.md](docs/pruebas.md).

## 9. Estructura del repositorio

```text
.github/workflows/ci.yml   Pipeline
docs/adr/                  Decisiones de arquitectura (ADR)
docs/pruebas.md            Pruebas y resultados
k3d/cluster.yaml           Definición del clúster
k8s/                       Manifiestos (Kustomize): web, envios, postgres, adminer, ingress
runbooks/                  Procedimientos de operación
Makefile                   Ciclo de vida completo
.env.example               Variables de ejemplo (el .env real nunca se sube)
```

## 10. Decisiones, limitaciones y autor

**Decisiones:** [ADR 001: k3d](docs/adr/001-k3d.md) ·
[ADR 002: PostgreSQL con Deployment y Recreate](docs/adr/002-postgres-deployment.md)

**Limitaciones:**

- Un solo equipo: no hay alta disponibilidad real.
- Traefik y CoreDNS tienen una sola réplica (ver prueba 5).
- `local-path` guarda los datos en un nodo, sin réplicas ni copias de seguridad.
- Sin HTTPS; los Secrets van en base64, no cifrados.

**Autor:** Marcos Gutiérrez · 2.º ASIR · Servicios de Red e Internet · Licencia [MIT](LICENSE)
