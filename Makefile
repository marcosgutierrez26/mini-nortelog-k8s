NS  := mini-nortelog
URL := http://localhost:8080
CLUSTER := mini-nortelog
IMAGES  := nginx:1.30.6-alpine traefik/whoami:v1.12.0 postgres:18.7-alpine adminer:6.3.2-standalone
.PHONY: cluster images secret deploy test stop start destroy

cluster:
	k3d cluster create --config k3d/cluster.yaml

secret:
	kubectl apply -f k8s/namespace.yaml
	kubectl create secret generic postgres-secret -n $(NS) \
	  --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
	kubectl label secret postgres-secret -n $(NS) \
	  app=postgres part-of=mini-nortelog --overwrite

deploy:
	kubectl apply -k k8s/
	kubectl rollout status deployment/web -n $(NS) --timeout=120s
	kubectl rollout status deployment/envios -n $(NS) --timeout=120s
	kubectl rollout status deployment/postgres -n $(NS) --timeout=180s
	kubectl rollout status deployment/adminer -n $(NS) --timeout=120s
	timeout 300 sh -c 'until kubectl -n kube-system get deployment traefik >/dev/null 2>&1; do sleep 5; done'
	kubectl -n kube-system rollout status deployment/traefik --timeout=180s
test:
	@echo "== web =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -H "Host: web.nortelog.localhost" $(URL) | grep -q NorteLog && echo "OK web"
	@echo "== envios =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -H "Host: envios.nortelog.localhost" $(URL) | grep -q Hostname && echo "OK envios"
	@echo "== adminer =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -o /dev/null -H "Host: adminer.nortelog.localhost" $(URL) && echo "OK adminer"
	@echo "== postgres =="
	kubectl exec -n $(NS) deployment/postgres -- pg_isready && echo "OK postgres"

images:
	for i in $(IMAGES); do docker pull --platform linux/amd64 $$i; done
	docker save --platform linux/amd64 -o /tmp/nortelog-images.tar $(IMAGES)
	k3d image import -c $(CLUSTER) /tmp/nortelog-images.tar
	rm -f /tmp/nortelog-images.tar
stop:
	k3d cluster stop $(CLUSTER)

start:
	k3d cluster start $(CLUSTER)
	kubectl wait --for=condition=Ready nodes --all --timeout=120s

destroy:
	k3d cluster delete $(CLUSTER)
