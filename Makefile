.PHONY: cluster

cluster:
	k3d cluster create --config k3d/cluster.yaml
