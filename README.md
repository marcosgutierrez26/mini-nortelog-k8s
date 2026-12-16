# mini-nortelog-k8s

[![CI](https://github.com/marcosgutierrez26/mini-nortelog-k8s/actions/workflows/ci.yml/badge.svg)](https://github.com/marcosgutierrez26/mini-nortelog-k8s/actions/workflows/ci.yml)

## 1. Qué es

Despliegue de los servicios de NorteLog, una empresa ficticia de logística, en un clúster Kubernetes local
creado con k3d. Todo está definido como código y se levanta con `make cluster secret deploy test`.

> **Summary (EN):** Local Kubernetes lab with k3d (1 server + 2 agents) running a fictional logistics company's services:
> an nginx website, a shipment-tracking service, PostgreSQL with persistent storage and Adminer, all behind Traefik.
> Reproducible with `make`, and deployed to a clean k3d cluster on every push by GitHub Actions.

## 2. Arquitectura

**Exterior:** Windows, WSL y los contenedores de k3d.

```mermaid
flowchart LR
  subgraph WIN["Windows 11"]
    NAV["Navegador<br/>*.nortelog.localhost:8080"]
    subgraph WSL["WSL2 · Ubuntu + Docker"]
      LB["k3d-serverlb<br/>8080 → 80"]
      S0["server-0<br/>control plane"]
      A0["agent-0"]
      A1["agent-1"]
    end
  end
  NAV --> LB
  LB --> S0
  LB --> A0
  LB --> A1
```

**Interior del clúster:** namespace `mini-nortelog`.

```mermaid
flowchart TB
  ING["Ingress (Traefik)"]
  ING -->|web.nortelog.localhost| SW["Service web"]
  ING -->|envios.nortelog.localhost| SE["Service envios"]
  ING -->|adminer.nortelog.localhost| SA["Service adminer"]
  SW --> DW["Deployment web<br/>2 Pods nginx"]
  SE --> DE["Deployment envios<br/>3 Pods whoami"]
  SA --> DA["Deployment adminer<br/>1 Pod"]
  DA -->|postgres:5432| SP["Service postgres"]
  SP --> DP["Deployment postgres<br/>1 Pod"]
  CM[("ConfigMap<br/>web-html")] -.-> DW
  SEC[("Secret<br/>postgres-secret")] -.-> DP
  DP --- PVC[("PVC 1Gi<br/>local-path")]
```

## 3. Tecnologías

| Herramienta | Para qué se usa |
|-------------|-----------------|
| k3d 5.9.0 | Crea el clúster con los nodos como contenedores de Docker |
| K3s v1.37.2 | Distribución ligera de Kubernetes que corre en cada nodo |
| Traefik | Ingress que trae K3s: reparte el tráfico por nombre de host |
| nginx 1.30.6 | Web corporativa, con el `index.html` en un ConfigMap |
| traefik/whoami 1.12.0 | Simula el seguimiento de envíos y muestra qué Pod responde |
| PostgreSQL 18.7 | Base de datos, con datos en un PVC de `local-path` |
| Adminer 6.3.2 | Administración web de PostgreSQL |
| Kustomize | Agrupa los manifiestos para `kubectl apply -k` |
| Make | Automatiza el ciclo de vida del clúster |
| GitHub Actions | Valida (yamllint, kubeconform, gitleaks) y despliega en un k3d limpio |

## 4. Requisitos previos

Probado en **Windows 11 con WSL2 (Ubuntu 26.04 LTS)**.

| Herramienta | Versión probada |
|-------------|-----------------|
| Docker Desktop / Engine | 4.94.0 / 29.8.2 |
| k3d | 5.9.0 |
| kubectl | 1.37.2 |
| GNU Make | 4.4.1 |

**Memoria:** el clúster completo con todo desplegado usa **unos 1,3 GB de RAM** (medido con `docker stats`).
Se recomiendan al menos 4 GB libres para WSL (probado con 15 GB). Con `make stop` se libera cuando no se usa.

## 5. Cómo levantarlo

```bash
git clone https://github.com/marcosgutierrez26/mini-nortelog-k8s.git
cd mini-nortelog-k8s
cp .env.example .env        # cambia la contraseña
make cluster secret deploy test
```

URLs desde el navegador de Windows:

- Web: http://web.nortelog.localhost:8080
- Envíos: http://envios.nortelog.localhost:8080
- Adminer: http://adminer.nortelog.localhost:8080 (motor PostgreSQL, servidor `postgres`)

| Objetivo | Qué hace |
|----------|----------|
| `make cluster` | Crea el clúster desde `k3d/cluster.yaml` |
| `make images` | Descarga las imágenes y las importa con `k3d image import` |
| `make secret` | Crea el Secret de PostgreSQL desde `.env` |
| `make deploy` | `kubectl apply -k k8s/` y espera a que todo esté listo |
| `make test` | Comprueba que las 3 URLs y PostgreSQL responden |
| `make stop` / `make start` | Para y arranca el clúster sin borrarlo |
| `make destroy` | Borra el clúster |

Paso a paso y solución de problemas: [runbook RB-01](runbooks/RB-01-despliegue-desde-cero.md).

## 6. Estructura del repositorio

```text
mini-nortelog-k8s/
├── README.md
├── LICENSE                  # MIT
├── .gitignore               # .env, kubeconfig
├── .env.example
├── Makefile
├── k3d/cluster.yaml         # definición del clúster
├── k8s/
│   ├── kustomization.yaml
│   ├── namespace.yaml
│   ├── web/                 # configmap, deployment, service
│   ├── envios/              # deployment, service
│   ├── postgres/            # deployment, service, pvc (el Secret NO)
│   ├── adminer/             # deployment, service
│   └── ingress.yaml
├── docs/
│   ├── pruebas.md
│   └── adr/                 # 001-k3d, 002-postgres-deployment
├── runbooks/RB-01-despliegue-desde-cero.md
└── .github/workflows/ci.yml
```

## 7. Pruebas realizadas

| Prueba | Resultado |
|--------|-----------|
| Autorreparación | Pod de la web repuesto en 4 s |
| Reparto de carga | 12 peticiones repartidas 4 / 4 / 4 entre los Pods de envíos |
| Escalado 3 → 5 → 2 | Correcto |
| Actualización y vuelta atrás | Envíos v1.12.0 → v1.11.0 → v1.12.0 sin cortes |
| Caída de un nodo | Ingress caído unos 5 min 30 s; recuperación automática |
| Persistencia | Sobrevive a borrar el Pod y a stop/start; se pierde con destroy |
| Reconstrucción total | De cero a las 3 URLs en 2 min 21 s |

Comandos, salidas y explicación: [docs/pruebas.md](docs/pruebas.md).

## 8. Limitaciones

- **k3d** simula varios nodos dentro de un solo equipo: si cae el equipo, cae todo ([ADR 001](docs/adr/001-k3d.md)).
- **local-path** guarda los datos en un volumen de un único nodo: sin réplicas ni copias de seguridad, y se pierden con `make destroy`.
- **PostgreSQL con una réplica** ([ADR 002](docs/adr/002-postgres-deployment.md)): mientras se reinicia no hay base de datos.
- **Traefik y CoreDNS** tienen una sola réplica: si cae su nodo, las URLs dejan de responder unos minutos (prueba 5).
- Sin HTTPS, y los Secrets van en base64, no cifrados.

## 9. Lo que he aprendido

Probar en una máquina limpia descubre fallos que el entorno de trabajo oculta: la pipeline encontró que PostgreSQL
necesitaba sondas y la reconstrucción total, que había que esperar a Traefik. La caída de un nodo me enseñó que
también las piezas del sistema necesitan réplicas, y la prueba de persistencia, dónde viven de verdad los datos.
Mejoraría el proyecto con varias réplicas de Traefik, copias de seguridad de PostgreSQL, escaneo de imágenes con Trivy,
contenedores sin root y NetworkPolicies.

## 10. Autor y licencia

**Marcos Gutiérrez** · 2.º ASIR · Servicios de Red e Internet · Licencia [MIT](LICENSE)

> Proyecto formativo: NorteLog es una empresa ficticia creada para este ejercicio.
