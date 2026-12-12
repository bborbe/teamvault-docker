REGISTRY ?= docker.io
IMAGE ?= bborbe/teamvault
VERSION ?= 0.16.1-fix

# BUILD_TARGET selects where `make build` runs. `local` uses the local Docker
# daemon; any other value names a cluster alias (sun / nukedev / nukeprod) and
# builds inside that cluster as a Job rendered from the shared build-job.yaml.
# The app source ref comes from TEAMVAULT_REF in the build context, so the
# cluster arm needs no build args of its own.
BUILD_TARGET ?= local
BUILD_NAMESPACE ?= build
BUILD_TIMEOUT ?= 3600
BUILD_REPO_URL ?= https://github.com/bborbe/teamvault-docker.git
BUILD_DOCKERFILE ?= Dockerfile
BUILD_PUSH_SECRET ?= buildkit-push
BUILD_SCRIPTS_URL ?= https://raw.githubusercontent.com/bborbe/coding/master/hack
BUILD_SCRIPTS_DIR ?= $(CURDIR)/.build-scripts
PUSH ?= true
REF ?= master

default: build

.PHONY: precommit
precommit: check

.PHONY: test
test: check

.PHONY: check
check:
	shellcheck files/entrypoint.sh

.PHONY: build
build:
ifeq ($(BUILD_TARGET),local)
	DOCKER_BUILDKIT=1 \
	docker build \
	--no-cache \
	--rm=true \
	--platform=linux/amd64 \
	--build-arg VERSION=$(VERSION) \
	--build-arg BUILD_GIT_VERSION=$$(git describe --tags --always --dirty) \
	--build-arg BUILD_GIT_COMMIT=$$(git rev-parse --short HEAD) \
	--build-arg BUILD_DATE=$$(date -u +%Y-%m-%dT%H:%M:%SZ) \
	-t $(REGISTRY)/$(IMAGE):$(VERSION) \
	-f Dockerfile .
else
	@mkdir -p $(BUILD_SCRIPTS_DIR)
	@curl -fsSL --retry 3 -H 'Cache-Control: no-cache' -o $(BUILD_SCRIPTS_DIR)/build-cluster.sh $(BUILD_SCRIPTS_URL)/build-cluster.sh
	@curl -fsSL --retry 3 -H 'Cache-Control: no-cache' -o $(BUILD_SCRIPTS_DIR)/build-job.yaml $(BUILD_SCRIPTS_URL)/build-job.yaml
	@cp hack/cluster-alias.sh $(BUILD_SCRIPTS_DIR)/
	@chmod +x $(BUILD_SCRIPTS_DIR)/build-cluster.sh
	BUILD_TARGET='$(BUILD_TARGET)' \
	NAMESPACE='$(BUILD_NAMESPACE)' \
	REPO_URL='$(BUILD_REPO_URL)' \
	REF='$(REF)' \
	TAG='$(VERSION)' \
	DOCKERFILE='$(BUILD_DOCKERFILE)' \
	IMAGE='$(REGISTRY)/$(IMAGE)' \
	PUSH='$(PUSH)' \
	PUSH_SECRET='$(BUILD_PUSH_SECRET)' \
	TIMEOUT='$(BUILD_TIMEOUT)' \
	$(BUILD_SCRIPTS_DIR)/build-cluster.sh
endif

# A cluster build pushes from inside the cluster; there is nothing local to
# push or remove, so both stay on the local arm only.
.PHONY: upload
upload:
ifeq ($(BUILD_TARGET),local)
	docker push $(REGISTRY)/$(IMAGE):$(VERSION)
endif

.PHONY: clean
clean:
ifeq ($(BUILD_TARGET),local)
	docker rmi $(REGISTRY)/$(IMAGE):$(VERSION) || true
endif

.PHONY: run
run:
	docker-compose up

.PHONY: start
start:
	docker-compose up -d

.PHONY: stop
stop:
	docker-compose down

.PHONY: logs
logs:
	docker-compose logs -f

.PHONY: superuser
superuser:
	docker-compose exec teamvault teamvault plumbing createsuperuser
