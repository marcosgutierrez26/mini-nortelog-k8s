# Pruebas de mini-nortelog-k8s

Pruebas realizadas el 16/12/2026 sobre el clúster k3d local (1 server + 2 agents, K3s v1.37.2).
Cada prueba incluye los comandos y su salida (resumida). Las capturas completas están en la memoria del proyecto.

| N.º | Prueba | Resultado |
|-----|--------|-----------|
| 1 | Autorreparación | Pod de la web repuesto en 4 s |
| 2 | Reparto de carga | 12 peticiones repartidas 4 / 4 / 4 |
| 3 | Escalado 3 → 5 → 2 | Correcto |
| 4 | Actualización y vuelta atrás | Envíos v1.12.0 → v1.11.0 → v1.12.0 |
| 5 | Caída de un nodo | Ingress caído unos 5 min 30 s; recuperación automática |
| 6 | Persistencia en tres niveles | Sobrevive a a) y b); se pierde en c) |
| 7 | Reconstrucción total | De cero a las 3 URLs en 2 min 21 s |

## 1. Autorreparación

```console
$ kubectl delete pod -n mini-nortelog web-78dcb8df89-4z2kr --wait=false
pod "web-78dcb8df89-4z2kr" deleted
$ kubectl get pods -n mini-nortelog -l app=web -w
web-78dcb8df89-jb2vb   1/1   Running   0   10h
web-78dcb8df89-ncw72   1/1   Running   0   4s
$ kubectl get deployment web -n mini-nortelog
web   2/2   2   2   10h
```

El ReplicaSet detecta que faltan réplicas y crea un Pod nuevo: en 4 segundos el Deployment vuelve a 2/2.

## 2. Reparto de carga

```console
$ for i in $(seq 1 12); do
    curl -s -H "Host: envios.nortelog.localhost" http://localhost:8080 | grep Hostname
  done | sort | uniq -c
      4 Hostname: envios-55f5f5bf9f-d2ftm
      4 Hostname: envios-55f5f5bf9f-ktm5k
      4 Hostname: envios-55f5f5bf9f-ppzsv
```

Traefik reparte las peticiones por turnos entre las tres réplicas.

## 3. Escalado 3 → 5 → 2

```console
$ kubectl scale deployment envios -n mini-nortelog --replicas=5
$ kubectl get pods -n mini-nortelog -l app=envios -o wide    # 5 Pods en agent-0, agent-1 y server-0
$ kubectl scale deployment envios -n mini-nortelog --replicas=2
$ kubectl get pods -n mini-nortelog -l app=envios            # 2 Pods
$ kubectl apply -k k8s/
deployment.apps/envios configured                            # vuelve a 3/3
```

`kubectl apply -k` devuelve el Deployment a las 3 réplicas del YAML: el repositorio es la fuente de verdad.

## 4. Actualización y vuelta atrás

```console
$ kubectl set image deployment/envios whoami=traefik/whoami:v1.11.0 -n mini-nortelog
$ kubectl rollout status deployment/envios -n mini-nortelog
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
deployment "envios" successfully rolled out
$ kubectl rollout history deployment/envios -n mini-nortelog
REVISION  CHANGE-CAUSE
1         <none>
2         <none>
$ kubectl rollout undo deployment/envios -n mini-nortelog
$ kubectl get deployment envios -n mini-nortelog -o jsonpath='{.spec.template.spec.containers[0].image}'
traefik/whoami:v1.12.0
```

La actualización progresiva cambia los Pods de uno en uno, así que el servicio no se interrumpe.
Al terminar se ejecuta `kubectl apply -k k8s/` para que el clúster vuelva a coincidir con el repositorio.

## 5. Caída de un nodo

```console
$ date +%T; k3d node stop k3d-mini-nortelog-agent-1
21:12:43
```

En `agent-1` estaban Traefik, un Pod de envíos y uno de la web.

| Hora | Nodo agent-1 | web | envios | adminer | PostgreSQL |
|------|--------------|-----|--------|---------|------------|
| 21:12:57 | Ready → NotReady | 000 | 000 | 000 | accepting connections |
| 21:18:14 | NotReady | Traefik recreado en server-0 | | | |
| 21:23:31 | NotReady | 200 | 200 | 200 | accepting connections |
| 21:24:25 | `k3d node start` → Ready | 200 | 200 | 200 | accepting connections |

**Qué sigue respondiendo:** PostgreSQL (estaba en otro nodo) y las réplicas de web y envíos de los nodos sanos.

**Qué falla:** las tres URLs, porque Traefik, que K3s instala con **una sola réplica**, estaba en `agent-1`.
CoreDNS también tiene una sola réplica y, si cae su nodo, falla la resolución de nombres dentro del clúster.

**Qué se recupera solo y cuánto tarda:** a los 5 minutos de margen por defecto Kubernetes recrea en los nodos sanos
los Pods del nodo caído. Las URLs vuelven a responder unos **5 min 30 s** después de parar el nodo.

## 6. Persistencia en tres niveles

```console
$ kubectl exec -n mini-nortelog deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "
    CREATE TABLE envios (id serial PRIMARY KEY, destino text);
    INSERT INTO envios (destino) VALUES ('"'"'Bilbao'"'"'), ('"'"'Oviedo'"'"'), ('"'"'Santander'"'"');"'
```

| Nivel | Acción | Resultado |
|-------|--------|-----------|
| a | `kubectl delete pod -l app=postgres` | 3 filas: los datos sobreviven |
| b | `make stop` y `make start` | 3 filas: los datos sobreviven |
| c | `make destroy` y `make cluster secret deploy` | `ERROR: relation "envios" does not exist`: los datos se pierden |

**Dónde guarda local-path los datos:**

```console
$ kubectl get pv -o custom-columns=RUTA:.spec.local.path,NODO:...
/var/lib/rancher/k3s/storage/pvc-95067216-..._mini-nortelog_postgres-data   k3d-mini-nortelog-agent-0
$ docker exec k3d-mini-nortelog-agent-0 ls /var/lib/rancher/k3s/storage/pvc-95067216-..._postgres-data
18
$ docker inspect k3d-mini-nortelog-agent-0 --format '{{range .Mounts}}{{.Type}} {{.Destination}}{{"\n"}}{{end}}'
volume /var/lib/rancher/k3s
...
```

**Explicación:** local-path guarda los datos en una carpeta del nodo (`/var/lib/rancher/k3s/storage`).
Como los nodos de k3d son contenedores de Docker, esa carpeta vive en un **volumen de Docker del contenedor del nodo**.

- **a)** Borrar el Pod no toca el PVC ni la carpeta: el Pod nuevo se monta en el mismo disco.
- **b)** `make stop` para los contenedores de los nodos sin borrarlos, y sus volúmenes siguen intactos.
- **c)** `make destroy` borra los contenedores de los nodos **y sus volúmenes**, así que los datos desaparecen.
  Para conservarlos haría falta una copia de seguridad (`pg_dump`) o montar una carpeta del equipo en los nodos.

## 7. Reconstrucción total

```console
$ make destroy
$ time make cluster images secret deploy test
...
OK web
OK envios
OK adminer
OK postgres

real    2m21.272s
```

De un clúster borrado a las tres URLs funcionando en **2 min 21 s**.
El primer intento falló en `make test` porque Traefik aún arrancaba; se añadió a `make deploy` la espera a Traefik.
