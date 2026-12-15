NS  := mini-nortelog
URL := http://localhost:8080

.PHONY: cluster secret deploy test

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

test:
	@echo "== web =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -H "Host: web.nortelog.localhost" $(URL) | grep -q NorteLog && echo "OK web"
	@echo "== envios =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -H "Host: envios.nortelog.localhost" $(URL) | grep -q Hostname && echo "OK envios"
	@echo "== adminer =="
	curl -fsS --retry 10 --retry-delay 3 --retry-all-errors -o /dev/null -H "Host: adminer.nortelog.localhost" $(URL) && echo "OK adminer"
	@echo "== postgres =="
	kubectl exec -n $(NS) deployment/postgres -- pg_isready && echo "OK postgres"
