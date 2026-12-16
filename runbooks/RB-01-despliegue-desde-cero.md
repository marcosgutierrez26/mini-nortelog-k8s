# RB-01: Despliegue desde cero

**Objetivo:** levantar mini-nortelog-k8s en un equipo nuevo y comprobar que funciona.
**Tiempo estimado:** 10 minutos la primera vez (descarga de imágenes), unos 3 después.

## 1. Comprobaciones previas

```bash
docker info --format '{{.ServerVersion}}'   # Docker Desktop abierto ("Engine running")
k3d version
kubectl version --client
make --version
```

El puerto 8080 del equipo tiene que estar libre.

## 2. Preparar el repositorio

```bash
git clone git@github.com:marcosgutierrez26/mini-nortelog-k8s.git
cd mini-nortelog-k8s
cp .env.example .env
nano .env      # cambiar POSTGRES_PASSWORD por una propia
```

El `.env` nunca se sube a Git (está en `.gitignore`).

## 3. Desplegar

```bash
make cluster images secret deploy test
```

Resultado esperado: `OK web`, `OK envios`, `OK adminer` y `OK postgres`.

## 4. Verificar

```bash
kubectl get nodes                       # 3 nodos Ready
kubectl get pods -n mini-nortelog       # 7 pods Running
kubectl get pvc -n mini-nortelog        # postgres-data Bound
```

Abrir en el navegador: http://web.nortelog.localhost:8080

## 5. Operación diaria

| Acción | Comando |
|--------|---------|
| Apagar al terminar | `make stop` |
| Encender | `make start` |
| Aplicar cambios de `k8s/` | `make deploy` |
| Cambiar credenciales | editar `.env` y `make secret` |
| Borrarlo todo | `make destroy` (se pierden los datos) |

## 6. Solución de problemas

| Síntoma | Causa | Solución |
|---------|-------|----------|
| `connection refused` en kubectl | Clúster parado o Docker Desktop cerrado | Abrir Docker Desktop y `make start` |
| `Cannot connect to the Docker daemon` | Docker Desktop cerrado o sin integración WSL | Abrir Docker Desktop y activar la integración de la distro |
| `make test` da `Empty reply from server` | Traefik aún arrancando o en un nodo caído | Esperar 1-2 min; `kubectl get pods -n kube-system -o wide` |
| `make images` muestra `content digest not found` | Imágenes multiplataforma | Ya resuelto con `--platform linux/amd64` en el Makefile |
| Pod de postgres en `CreateContainerConfigError` | Falta el Secret | `make secret` |
| `missing separator` al usar make | Espacios en lugar de TAB en el Makefile | Revisar con `cat -A Makefile` (debe verse `^I`) |
| Adminer no conecta | Motor MySQL seleccionado | Elegir **PostgreSQL**, servidor `postgres` |
