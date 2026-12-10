.PHONY: cluster secret

cluster:
	k3d cluster create --config k3d/cluster.yaml

secret:
	kubectl apply -f k8s/namespace.yaml
	kubectl create secret generic postgres-secret -n mini-nortelog \
	  --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
	kubectl label secret postgres-secret -n mini-nortelog \
	  app=postgres part-of=mini-nortelog --overwrite
