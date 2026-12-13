# Multi-container Fibonacci app — Kubernetes helpers
# Requires: kubectl and a running cluster (Docker Desktop, minikube, kind, etc.)

K8S_DIR       := k8s
PGPASSWORD    ?= postgres_password
SECRET_NAME   := pgpassword
NAMESPACE     ?=
DOCKER_USER   ?= atiqulhaque
IMAGE_TAG     ?= latest
PLATFORM      ?= linux/amd64
BUILDX        ?= docker buildx build --platform $(PLATFORM)

KUBECTL       := kubectl $(if $(NAMESPACE),-n $(NAMESPACE),)

CLIENT_IMAGE  := $(DOCKER_USER)/multi-client:$(IMAGE_TAG)
SERVER_IMAGE  := $(DOCKER_USER)/multi-server:$(IMAGE_TAG)
WORKER_IMAGE  := $(DOCKER_USER)/multi-worker:$(IMAGE_TAG)
NESTJS_IMAGE  := $(DOCKER_USER)/multi-nest-api:$(IMAGE_TAG)
NGINX_IMAGE   := $(DOCKER_USER)/multi-nginx:$(IMAGE_TAG)

INGRESS_URL   := https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.3/deploy/static/provider/cloud/deploy.yaml

.PHONY: check-cluster
check-cluster:
	@$(KUBECTL) cluster-info >/dev/null 2>&1 || ( \
		echo "ERROR: Cannot connect to the Kubernetes cluster."; \
		echo ""; \
		echo "Current context: $$($(KUBECTL) config current-context 2>/dev/null || echo unknown)"; \
		echo ""; \
		echo "Start your cluster first:"; \
		echo "  minikube:       make start-minikube"; \
		echo "  Docker Desktop: Settings → Kubernetes → Enable Kubernetes"; \
		echo ""; \
		exit 1 \
	)

.PHONY: start-minikube
start-minikube: ## Start minikube (your current kubectl context)
	minikube start

.PHONY: help
help: ## Show available targets
	@echo "Usage: make <target>"
	@echo ""
	@grep -E '^[a-zA-Z0-9_.-]+:.*?## ' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-22s\033[0m %s\n", $$1, $$2}'

.PHONY: create-secret
create-secret: check-cluster ## Create or update the Postgres password secret
	$(KUBECTL) create secret generic $(SECRET_NAME) \
		--from-literal=PGPASSWORD=$(PGPASSWORD) \
		--dry-run=client -o yaml | $(KUBECTL) apply -f -

.PHONY: deploy
deploy: create-secret ## Apply all manifests (PVC → data stores → app → ingress)
	$(KUBECTL) apply -f $(K8S_DIR)/database-persistent-volume-claim.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/postgres-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/postgres-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/redis-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/redis-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/kafka-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/kafka-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/server-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/server-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/nestjs-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/nestjs-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/worker-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/client-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/client-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/ingress.yaml
	@echo ""
	@echo "Deployed. Run 'make tunnel' then open http://localhost:8080"
	@echo "Or run: make open"

.PHONY: delete
delete: ## Remove all Kubernetes resources
	$(KUBECTL) delete -f $(K8S_DIR)/ --ignore-not-found
	@echo "Resources deleted. Secret '$(SECRET_NAME)' was not removed (run 'make delete-secret' to remove it)."

.PHONY: delete-secret
delete-secret: ## Remove the Postgres password secret
	$(KUBECTL) delete secret $(SECRET_NAME) --ignore-not-found

.PHONY: delete-all
delete-all: delete delete-secret ## Remove manifests and the secret

.PHONY: status
status: check-cluster ## Show pods, services, deployments, PVCs, and ingress
	$(KUBECTL) get pods,services,deployments,pvc,ingress

.PHONY: wait
wait: check-cluster ## Wait until app pods are ready (ignores failed/old ReplicaSets)
	@echo "Waiting for app pods (web, server, nestjs, worker, postgres, redis)..."
	$(KUBECTL) wait --for=condition=ready pod \
		-l 'component in (web,server,nestjs,worker,postgres,redis)' \
		--timeout=300s
	@echo "All app pods ready."

.PHONY: install-ingress
install-ingress: check-cluster ## Install the nginx ingress controller (once per cluster)
	@if [ "$$($(KUBECTL) config current-context)" = "minikube" ]; then \
		echo "Enabling minikube ingress addon..."; \
		minikube addons enable ingress; \
	else \
		echo "Installing ingress-nginx for cloud/Docker Desktop..."; \
		$(KUBECTL) apply -f $(INGRESS_URL); \
		echo "Waiting for ingress controller..."; \
		$(KUBECTL) wait --namespace ingress-nginx \
			--for=condition=ready pod \
			--selector=app.kubernetes.io/component=controller \
			--timeout=300s; \
	fi

.PHONY: tunnel
tunnel: check-cluster ## Forward ingress to http://localhost:8080 (keep this terminal open)
	@if lsof -iTCP:8080 -sTCP:LISTEN >/dev/null 2>&1; then \
		echo "Port 8080 is already in use — tunnel is probably already running."; \
		echo "Open http://localhost:8080"; \
		echo "To restart: make tunnel-stop && make tunnel"; \
		exit 0; \
	fi
	@echo "App available at http://localhost:8080"
	@echo "Keep this terminal open — if it stops, the site will go down."
	@while true; do \
		$(KUBECTL) port-forward -n ingress-nginx service/ingress-nginx-controller 8080:80; \
		echo "Tunnel stopped — restarting in 2s..."; \
		sleep 2; \
	done

.PHONY: tunnel-bg
tunnel-bg: check-cluster ## Start ingress port-forward in the background (auto-restarts)
	@if lsof -iTCP:8080 -sTCP:LISTEN >/dev/null 2>&1; then \
		echo "Ingress tunnel already running at http://localhost:8080"; \
	elif pgrep -f "port-forward.*ingress-nginx-controller.*8080:80" >/dev/null 2>&1; then \
		echo "Ingress tunnel process already running at http://localhost:8080"; \
	else \
		nohup bash -c 'while true; do kubectl port-forward -n ingress-nginx service/ingress-nginx-controller 8080:80 >>/tmp/k8s-tunnel-8080.log 2>&1; sleep 2; done' >/dev/null 2>&1 & \
		sleep 2; \
		echo "Ingress tunnel started at http://localhost:8080"; \
	fi
	@echo "Stop with: make tunnel-stop"

.PHONY: tunnel-stop
tunnel-stop: ## Stop background ingress tunnel
	@pkill -f "port-forward.*ingress-nginx-controller.*8080:80" 2>/dev/null || true
	@pkill -f "while true; do kubectl port-forward -n ingress-nginx" 2>/dev/null || true
	@pkill -f "kubectl port-forward -n ingress-nginx" 2>/dev/null || true
	@sleep 1
	@echo "Tunnel stopped."

.PHONY: open
open: tunnel-bg ## Open the app in the browser
	@sleep 1
	@open http://localhost:8080
	@echo "Opened http://localhost:8080"
	@echo "If the page does not load: make tunnel-stop && make tunnel"

.PHONY: port-forward
port-forward: ## Port-forward client (3000) and server (5000) without ingress
	@echo "Client: http://localhost:3000  |  API: http://localhost:5000"
	$(KUBECTL) port-forward service/client-cluster-ip-service 3000:3000 &
	$(KUBECTL) port-forward service/server-cluster-ip-service 5000:5000

.PHONY: logs-server
logs-server: ## Tail server pod logs
	$(KUBECTL) logs -l component=server --tail=100 -f

.PHONY: logs-client
logs-client: ## Tail client pod logs
	$(KUBECTL) logs -l component=web --tail=100 -f

.PHONY: logs-worker
logs-worker: ## Tail worker pod logs
	$(KUBECTL) logs -l component=worker --tail=100 -f

.PHONY: logs-postgres
logs-postgres: ## Tail postgres pod logs
	$(KUBECTL) logs -l component=postgres --tail=100 -f

.PHONY: logs-nestjs
logs-nestjs: ## Tail NestJS API logs
	$(KUBECTL) logs -l component=nestjs --tail=100 -f

.PHONY: fix-postgres
fix-postgres: check-cluster ## Reset postgres PVC and redeploy (fixes CrashLoopBackOff)
	$(KUBECTL) delete deployment postgres-deployment --ignore-not-found
	$(KUBECTL) delete pvc database-persistent-volume-claim --ignore-not-found
	$(KUBECTL) apply -f $(K8S_DIR)/database-persistent-volume-claim.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/postgres-deployment.yaml
	$(KUBECTL) rollout restart deployment/server-deployment
	@echo "Postgres reset. Run 'make wait' then 'make open'."

.PHONY: build
build: ## Build all production Docker images locally
	docker build -t $(CLIENT_IMAGE) ./client
	docker build -t $(SERVER_IMAGE) ./server
	docker build -t $(WORKER_IMAGE) ./worker
	docker build -t $(NESTJS_IMAGE) ./nestjs-server
	docker build -t $(NGINX_IMAGE) ./nginx

.PHONY: push
push: ## Push all images to Docker Hub (run 'docker login' first)
	docker push $(CLIENT_IMAGE)
	docker push $(SERVER_IMAGE)
	docker push $(WORKER_IMAGE)
	docker push $(NESTJS_IMAGE)
	docker push $(NGINX_IMAGE)

.PHONY: publish
publish: build push ## Build and push all images to Docker Hub

.PHONY: setup-buildx
setup-buildx: ## Create/use a buildx builder (required for cross-platform builds)
	@docker buildx inspect multiarch >/dev/null 2>&1 || \
		docker buildx create --name multiarch --use
	@docker buildx use multiarch

.PHONY: publish-amd64
publish-amd64: setup-buildx ## Build and push linux/amd64 images for AWS EC2 (t3/t2)
	$(BUILDX) -t $(CLIENT_IMAGE) ./client --push
	$(BUILDX) -t $(SERVER_IMAGE) ./server --push
	$(BUILDX) -t $(WORKER_IMAGE) ./worker --push
	$(BUILDX) -t $(NESTJS_IMAGE) ./nestjs-server --push
	$(BUILDX) -t $(NGINX_IMAGE) ./nginx --push
	@echo ""
	@echo "Pushed amd64 images for EC2. On the server run:"
	@echo "  kubectl rollout restart deployment/client-deployment deployment/server-deployment deployment/worker-deployment deployment/nestjs-deployment"

.PHONY: minikube-build
minikube-build: ## Build images inside minikube's Docker daemon
	eval $$(minikube docker-env) && $(MAKE) build IMAGE_TAG=local

.PHONY: set-local-images
set-local-images: check-cluster create-secret ## Apply manifests and point deployments at minikube :local images
	@echo "Applying all Kubernetes manifests..."
	$(KUBECTL) apply -f $(K8S_DIR)/
	@echo "Setting local images (tag=local)..."
	$(KUBECTL) set image deployment/client-deployment client=$(DOCKER_USER)/multi-client:local
	$(KUBECTL) set image deployment/server-deployment server=$(DOCKER_USER)/multi-server:local
	$(KUBECTL) set image deployment/worker-deployment worker=$(DOCKER_USER)/multi-worker:local
	$(KUBECTL) set image deployment/nestjs-deployment nestjs=$(DOCKER_USER)/multi-nest-api:local
	$(KUBECTL) patch deployment client-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"client","imagePullPolicy":"Never"}]}}}}'
	$(KUBECTL) patch deployment server-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"server","imagePullPolicy":"Never"}]}}}}'
	$(KUBECTL) patch deployment worker-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"worker","imagePullPolicy":"Never"}]}}}}'
	$(KUBECTL) patch deployment nestjs-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"nestjs","imagePullPolicy":"Never"}]}}}}'

.PHONY: rebuild-nestjs
rebuild-nestjs: check-cluster ## Rebuild NestJS image and restart pods
	$(eval NEST_TAG := local-$(shell date +%Y%m%d%H%M%S))
	@echo "Building $(DOCKER_USER)/multi-nest-api:$(NEST_TAG) ..."
	eval $$(minikube docker-env) && docker build --no-cache -t $(DOCKER_USER)/multi-nest-api:$(NEST_TAG) ./nestjs-server
	$(KUBECTL) set image deployment/nestjs-deployment nestjs=$(DOCKER_USER)/multi-nest-api:$(NEST_TAG)
	$(KUBECTL) patch deployment nestjs-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"nestjs","imagePullPolicy":"Never"}]}}}}'
	$(KUBECTL) rollout status deployment/nestjs-deployment --timeout=120s
	@echo "NestJS updated: $(DOCKER_USER)/multi-nest-api:$(NEST_TAG)"

.PHONY: rebuild-app
rebuild-app: rebuild-nestjs rebuild-client ## Rebuild NestJS + client images

.PHONY: rebuild-client
rebuild-client: check-cluster ## Rebuild client image and force pods to pick it up
	$(eval CLIENT_TAG := local-$(shell date +%Y%m%d%H%M%S))
	@echo "Building $(DOCKER_USER)/multi-client:$(CLIENT_TAG) ..."
	eval $$(minikube docker-env) && docker build --no-cache -t $(DOCKER_USER)/multi-client:$(CLIENT_TAG) ./client
	$(KUBECTL) set image deployment/client-deployment client=$(DOCKER_USER)/multi-client:$(CLIENT_TAG)
	$(KUBECTL) patch deployment client-deployment -p '{"spec":{"template":{"spec":{"containers":[{"name":"client","imagePullPolicy":"Never"}]}}}}'
	$(KUBECTL) rollout status deployment/client-deployment --timeout=120s
	@echo ""
	@echo "Client updated: $(DOCKER_USER)/multi-client:$(CLIENT_TAG)"
	@echo "Hard-refresh browser (Cmd+Shift+R) or use Incognito, then: make open"

.PHONY: deploy-local
deploy-local: minikube-build set-local-images rollout wait ## Build in minikube, set local images, and restart
	@echo "Local images deployed. Run 'make open' to access the app."

.PHONY: ci-deploy
ci-deploy: check-cluster ## Apply manifests and roll out app images (GitHub Actions / CI)
	$(KUBECTL) apply -f $(K8S_DIR)/database-persistent-volume-claim.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/postgres-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/postgres-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/redis-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/redis-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/kafka-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/kafka-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/server-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/server-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/nestjs-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/nestjs-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/worker-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/client-cluster-ip-service.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/client-deployment.yaml
	$(KUBECTL) apply -f $(K8S_DIR)/ingress.yaml
	$(KUBECTL) set image deployment/client-deployment client=$(CLIENT_IMAGE)
	$(KUBECTL) set image deployment/server-deployment server=$(SERVER_IMAGE)
	$(KUBECTL) set image deployment/worker-deployment worker=$(WORKER_IMAGE)
	$(KUBECTL) set image deployment/nestjs-deployment nestjs=$(NESTJS_IMAGE)
	$(KUBECTL) rollout status deployment/client-deployment --timeout=180s
	$(KUBECTL) rollout status deployment/server-deployment --timeout=180s
	$(KUBECTL) rollout status deployment/worker-deployment --timeout=180s
	$(KUBECTL) rollout status deployment/nestjs-deployment --timeout=180s
	@echo "Deployed $(CLIENT_IMAGE), $(SERVER_IMAGE), $(WORKER_IMAGE), $(NESTJS_IMAGE)"

.PHONY: rollout
rollout: ## Restart all app deployments to pick up new images
	$(KUBECTL) rollout restart deployment/client-deployment
	$(KUBECTL) rollout restart deployment/server-deployment
	$(KUBECTL) rollout restart deployment/worker-deployment
	$(KUBECTL) rollout restart deployment/nestjs-deployment
	$(KUBECTL) rollout restart deployment/postgres-deployment
	$(KUBECTL) rollout restart deployment/redis-deployment

.PHONY: setup
setup: start-minikube install-ingress deploy wait tunnel-bg ## First-time setup: start minikube + ingress + deploy
	@echo ""
	@echo "Ready at http://localhost:8080"
	@$(MAKE) open

# ---------------------------------------------------------------------------
# Logging: Fluent Bit + Loki + Grafana (Helm)
# ---------------------------------------------------------------------------
LOGGING_NS       := logging
LOGGING_DIR      := $(K8S_DIR)/logging
LOKI_CHART       := grafana/loki
FLUENTBIT_CHART  := grafana/fluent-bit
GRAFANA_CHART    := grafana/grafana

.PHONY: logging-install
logging-install: check-cluster ## Install Fluent Bit + Loki + Grafana into namespace logging
	@command -v helm >/dev/null 2>&1 || (echo "ERROR: helm is required. Install: brew install helm"; exit 1)
	helm repo add grafana https://grafana.github.io/helm-charts >/dev/null 2>&1 || true
	helm repo update grafana
	kubectl create namespace $(LOGGING_NS) --dry-run=client -o yaml | kubectl apply -f -
	helm upgrade --install loki $(LOKI_CHART) \
		--namespace $(LOGGING_NS) \
		--values $(LOGGING_DIR)/loki-values.yaml \
		--wait --timeout 10m
	helm upgrade --install fluent-bit $(FLUENTBIT_CHART) \
		--namespace $(LOGGING_NS) \
		--values $(LOGGING_DIR)/fluent-bit-values.yaml \
		--wait --timeout 5m
	helm upgrade --install grafana $(GRAFANA_CHART) \
		--namespace $(LOGGING_NS) \
		--values $(LOGGING_DIR)/grafana-values.yaml \
		--wait --timeout 5m
	kubectl apply -f $(LOGGING_DIR)/grafana-ingress.yaml
	@echo ""
	@echo "Logging stack installed in namespace '$(LOGGING_NS)'."
	@echo "Open: http://localhost:8080/grafana  (needs make tunnel)"

.PHONY: logging-wait
logging-wait: check-cluster ## Wait for Loki / Fluent Bit / Grafana pods
	kubectl wait -n $(LOGGING_NS) --for=condition=ready pod -l app.kubernetes.io/name=loki --timeout=300s || true
	kubectl wait -n $(LOGGING_NS) --for=condition=ready pod -l app.kubernetes.io/name=fluent-bit --timeout=180s || true
	kubectl wait -n $(LOGGING_NS) --for=condition=ready pod -l app.kubernetes.io/name=grafana --timeout=180s
	kubectl get pods -n $(LOGGING_NS)

.PHONY: logging-open
logging-open: check-cluster tunnel-bg ## Open Grafana via app tunnel (no separate port-forward)
	@kubectl apply -f $(LOGGING_DIR)/grafana-ingress.yaml >/dev/null
	@sleep 1
	@open http://localhost:8080/grafana 2>/dev/null || true
	@echo "Grafana: http://localhost:8080/grafana"
	@echo "Anonymous Admin is enabled (no login needed for local)."
	@echo "Or login: admin / admin"
	@echo "Explore → Loki → {namespace=\"default\"}"

.PHONY: logging-status
logging-status: check-cluster ## Show logging stack pods and services
	kubectl get pods,svc -n $(LOGGING_NS)

.PHONY: logging-uninstall
logging-uninstall: check-cluster ## Remove Fluent Bit + Loki + Grafana
	helm uninstall grafana -n $(LOGGING_NS) --ignore-not-found || true
	helm uninstall fluent-bit -n $(LOGGING_NS) --ignore-not-found || true
	helm uninstall loki -n $(LOGGING_NS) --ignore-not-found || true
	kubectl delete namespace $(LOGGING_NS) --ignore-not-found
	@echo "Logging stack removed."
