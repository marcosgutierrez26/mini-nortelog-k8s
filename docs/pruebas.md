# Pruebas de mini-nortelog-k8s

Pruebas manuales realizadas el 16/12/2026 sobre el clúster k3d local
(1 server + 2 agents, K3s v1.37.2). Las capturas están en la memoria del proyecto.

| N.º | Prueba | Resultado |
|-----|--------|-----------|
| 1 | Autorreparación | Superada |
| 2 | Reparto de carga | Superada |
| 3 | Escalado 3 → 5 → 2 | Superada |
| 4 | Actualización fallida y vuelta atrás | Superada |
| 5 | Caída de un nodo | Superada, con hallazgo |
| 6 | Persistencia en tres niveles | Superada |
| 7 | Reconstrucción total | Superada, con corrección |

## 1. Autorreparación

**Objetivo:** comprobar que Kubernetes repone un pod borrado.

```bash
kubectl delete pod -n mini-nortelog <pod-de-envios> --wait=false
kubectl get pods -n mini-nortelog -l app=envios -w
kubectl get deployment envios -n mini-nortelog
```

**Resultado:** a los 6 segundos había un pod nuevo en Running y el Deployment volvía a 3/3.

## 2. Reparto de carga

**Objetivo:** comprobar que el tráfico se reparte entre las réplicas.

```bash
for i in $(seq 1 12); do
  curl -s -H "Host: envios.nortelog.localhost" http://localhost:8080 | grep Hostname
done | sort | uniq -c
```

**Resultado:** 12 peticiones repartidas 4 / 4 / 4 entre las tres réplicas.

## 3. Escalado 3 → 5 → 2

**Objetivo:** cambiar el número de réplicas en caliente y volver al estado del repositorio.

```bash
kubectl scale deployment envios -n mini-nortelog --replicas=5
kubectl scale deployment envios -n mini-nortelog --replicas=2
kubectl apply -k k8s/
```

**Resultado:** 5 pods repartidos por los tres nodos, después 2, y `apply -k` devolvió
el Deployment a las 3 réplicas del YAML (el repositorio es la fuente de verdad).

## 4. Actualización fallida y vuelta atrás

**Objetivo:** simular una versión defectuosa y deshacerla.

```bash
kubectl set image deployment/web nginx=nginx:9.99-no-existe -n mini-nortelog
curl -s -H "Host: web.nortelog.localhost" http://localhost:8080 | grep "<h1>"
kubectl rollout undo deployment/web -n mini-nortelog
kubectl apply -k k8s/
```

**Resultado:** el pod nuevo quedó en ErrImagePull, pero la actualización progresiva
mantuvo los 2 pods antiguos y la web no dejó de responder. `rollout undo` restauró la versión buena.

## 5. Caída de un nodo

**Objetivo:** apagar `agent-1` y ver cómo reacciona el clúster.

```bash
docker stop k3d-mini-nortelog-agent-1
kubectl get nodes -w
kubectl get pods -n mini-nortelog -o wide
docker start k3d-mini-nortelog-agent-1
```

**Resultado:**

- El nodo pasó a NotReady en unos 40 segundos.
- A los 5 minutos (margen por defecto de Kubernetes) los pods de `agent-1` se
  recrearon en `server-0` y `agent-0`, y `make test` volvió a dar 4 OK.
- Al arrancar de nuevo el nodo, volvió a Ready.

**Hallazgo:** durante esos 5 minutos el Ingress respondía `Empty reply from server`
y la resolución de nombres falló, aunque las aplicaciones tenían réplicas sanas.
Traefik y CoreDNS, que K3s instala con **una sola réplica**, estaban en `agent-1`:
son puntos únicos de fallo. En producción se ejecutarían con varias réplicas.

## 6. Persistencia en tres niveles

**Objetivo:** comprobar que los datos de PostgreSQL sobreviven.

```bash
kubectl exec -n mini-nortelog deploy/postgres -- sh -c \
  'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT * FROM envios;"'
```

Se creó la tabla `envios` con 3 filas (Bilbao, Oviedo, Santander) y se consultó después de cada nivel:

| Nivel | Acción | Datos |
|-------|--------|-------|
| 1 | `kubectl delete pod -l app=postgres` | 3 filas |
| 2 | `kubectl delete deployment postgres` y `make deploy` | 3 filas (PVC siempre Bound) |
| 3 | `k3d cluster stop` y `k3d cluster start` | 3 filas |

**Resultado:** los datos viven en el PVC, no en el contenedor.

## 7. Reconstrucción total

**Objetivo:** borrar el clúster y levantarlo de nuevo con un solo comando.

```bash
make destroy
time make cluster images secret deploy test
```

**Resultado:** de cero a los 4 OK en **2 min 21 s**.

**Corrección:** el primer intento falló en `make test` porque Traefik aún estaba
arrancando en el clúster nuevo. Se añadió a `make deploy` la espera a Traefik.

**Limitación:** al destruir el clúster se pierde el volumen, y con él los datos.
En producción haría falta una copia de seguridad externa.
