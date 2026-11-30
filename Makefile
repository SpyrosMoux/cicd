# Define variables for reuse
GO_BUILD_CMD = go build -o
API_DIR = cmd/api
RUNNER_DIR = cmd/runner
LOGCOLLECTOR_DIR = cmd/logcollector
BUILD_DIR = build
DOCKER_REPO = ghcr.io/spyrosmoux/cicd
SMEE_URL = https://smee.io/vgX1mcHUonHXl1Hh
PROXY_PORT ?= 8080
PLATFORM ?= linux/amd64
TAG ?= latest

# Default targets
.PHONY: build-api build-runner build-all \
        build-api-docker build-runner-docker build-all-docker \
        deploy-local-deps deploy-local-runner deploy-local-api deploy-local \
        deploy-docker-deps deploy-docker-runner deploy-docker-api deploy-docker \
        proxy-webhook clean

# Binary builds
build-api:
	$(GO_BUILD_CMD) $(BUILD_DIR)/api/ $(API_DIR)/main.go

build-runner:
	$(GO_BUILD_CMD) $(BUILD_DIR)/runner/ $(RUNNER_DIR)/main.go

build-logcollector:
	$(GO_BUILD_CMD) $(BUILD_DIR)/logcollector/ $(LOGCOLLECTOR_DIR)/main.go

build-all: build-api build-runner build-logcollector

# Docker builds with optional tag argument
build-api-docker:
	docker build -t $(DOCKER_REPO)/api:$(TAG) . -f docker/Dockerfile.api --platform $(PLATFORM)
	docker push $(DOCKER_REPO)/api:$(TAG)

build-runner-docker:
	docker build -t $(DOCKER_REPO)/runner:$(TAG) . -f docker/Dockerfile.runner --platform $(PLATFORM)
	docker push $(DOCKER_REPO)/runner:$(TAG)

build-logcollector-docker:
	docker build -t $(DOCKER_REPO)/logcollector:$(TAG) . -f docker/Dockerfile.logcollector --platform $(PLATFORM)
	docker push $(DOCKER_REPO)/logcollector:$(TAG)

build-ui-docker:
	docker build -t $(DOCKER_REPO)/ui:$(TAG) . -f docker/Dockerfile.ui --platform $(PLATFORM)
	docker push $(DOCKER_REPO)/ui:$(TAG)

build-all-docker: build-api-docker build-runner-docker build-logcollector-docker build-ui-docker

.PHONY: build-ui build-ui-docker dev-ui typecheck-ui test-ui test-ui-dev deploy-dashboard deploy-local-ui

build-ui:
	npm --prefix ui run build

dev-ui: deploy-local-api deploy-local-logcollector
	npm --prefix ui run dev

typecheck-ui:
	npm --prefix ui run typecheck

test-ui:
	npm --prefix ui run test:config
	npm --prefix ui run test:browser

test-ui-dev:
	npm --prefix ui run test:config
	npm --prefix ui run test:browser:dev

deploy-dashboard: deploy-local-api deploy-local-logcollector deploy-local-ui

# # Local deployments
#
# ISSUES:
# 	1. runner directory /flowforge
# 	2. dependencies
# 	3. prefer make dev (don't know if it fits, something to think about)
# 	4. how to trigger pipeline locally
#
# deploy-local-api:
# 	go run $(API_DIR)/main.go
#
# deploy-local-runner:
# 	go run $(RUNNER_DIR)/main.go
#
# deploy-local-logcollector:
# 	go run $(LOGCOLLECTOR_DIR)/main.go
#
# deploy-local: deploy-local-api deploy-local-runner deploy-local-logcollector

# Docker deployments
deploy-docker-deps:
	docker compose -f docker/docker-compose.deps.yaml up -d

deploy-docker-runner: deploy-docker-deps
	docker compose -f docker/docker-compose.runner.yaml up -d

deploy-docker-api: deploy-docker-deps
	docker compose -f docker/docker-compose.api.yaml up -d

deploy-docker-logcollector: deploy-docker-deps
	docker compose -f docker/docker-compose.logcollector.yaml up -d

deploy-docker-ui: deploy-docker-api deploy-docker-logcollector
	docker compose -f docker/docker-compose.ui.yaml up -d --build

deploy-docker: deploy-docker-deps deploy-docker-runner deploy-docker-api deploy-docker-logcollector deploy-docker-ui

deploy-dev-server:
	docker compose -f docker/docker-compose.dev-server.yaml pull
	docker compose -f docker/docker-compose.dev-server.yaml up -d

# Proxy webhook for local development
proxy-webhook:
	smee -u $(SMEE_URL) -p $(PROXY_PORT) -P /app/cicd/api/gh/webhook

# Clean up builds and Docker containers
clean:
	rm -rf $(BUILD_DIR)/*
	docker compose -f docker/docker-compose.deps.yaml down
	docker compose -f docker/docker-compose.runner.yaml down
	docker compose -f docker/docker-compose.api.yaml down
	docker compose -f docker/docker-compose.logcollector.yaml down
	docker compose -f docker/docker-compose.ui.yaml down

k8s:
	kubectl apply -k kubernetes/kustomize/overlays/flowforge

k8s-down:
	kubectl delete -k kubernetes/kustomize/overlays/flowforge

install-keda:
	kustomize build kubernetes/kustomize/overlays/keda --enable-helm > keda.yaml
	kubectl apply --server-side -f keda.yaml
