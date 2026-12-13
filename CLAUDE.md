# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

### Local development (Docker Compose, hot reload)

```bash
docker compose up --build          # app at http://localhost:3050
docker compose logs api            # services: nginx, client, api, nest-api, worker, postgres, redis, kafka
docker compose down -v             # stop and wipe volumes
```

Source directories are bind-mounted over `/app`, with `node_modules` kept in an anonymous volume. After changing dependencies, rebuild with `docker compose up --build -V`.

### Tests and builds

There is no lint script, and only the client has a test runner. `client/src/App.test.js` is an empty placeholder, so a passing run verifies very little.

```bash
# All client tests, as CI runs them
docker build -t client-test -f client/Dockerfile.dev client
docker run --rm -e CI=true client-test npm test -- --watchAll=false

# A single test file (append -t "<name>" for a single test)
docker compose run --rm -e CI=true client npm test -- --watchAll=false App.test.js

# Type-check and compile the NestJS app
docker compose run --rm nest-api npm run build
```

### Kubernetes (minikube)

```bash
make help              # all targets
make setup             # first run: minikube, ingress, secret, manifests, tunnel
make deploy-local      # build images inside minikube and run the local code
make rebuild-client    # or rebuild-nestjs: rebuild one service with a fresh tag
make tunnel            # app at http://localhost:8080 (the minikube IP is unreachable on macOS)
make logging-install   # Helm: Fluent Bit + Loki + Grafana, served at /grafana
```

`make deploy` applies the manifests with their published `atiqulhaque/*:latest` images, so it does not run local code and it undoes the image tags set by `deploy-local`.

## Architecture

A Fibonacci calculator split across several services:

- `client/`: React 16 (react-scripts 3.4.3, react-router 4).
- `server/`: Express API, plain CommonJS, layered as `routes/` → `handlers/` → `db/postgres.js`, `redis.js`, `kafka.js`.
- `worker/`: Kafka consumer that computes the numbers.
- `nestjs-server/`: a separate NestJS/TypeORM API for reading stored indexes and for the Notes CRUD.

**Calculation flow:** `POST /values` writes a `Nothing yet!` placeholder to the Redis hash `values`, inserts the index into the Postgres table `values`, and produces a job on the Kafka topic `fibonacci-jobs`. The worker consumes it and overwrites the Redis field with the result. The client polls `/api/values/current` (Redis) every 2 seconds and reads `/api/values/all` (Postgres).

**Shared state:** both APIs use the same Postgres database. Express creates and writes the `values` table, which NestJS only reads through raw SQL. NestJS owns the `notes` table. TypeORM has `synchronize: false`, so tables are created by hand-written `CREATE TABLE IF NOT EXISTS` at startup, and a schema change to an existing table needs its own SQL.

**Routing:** the client calls `/api/*` (Express) and `/api/nest/*` (NestJS). The proxy strips the prefix, so route definitions in both apps omit it. The rules exist twice and must stay in step: `nginx/default.conf` (Compose) and `k8s/ingress.yaml` (Kubernetes). `client/nginx/default.conf` is different: it only serves the built React app on port 3000.

**Configuration** is all environment variables, defined separately in `docker-compose.yml`, `docker-compose.prod.yml` and `k8s/*-deployment.yaml`. Hostnames differ between them (`kafka` vs `kafka-cluster-ip-service`), including Kafka's advertised listener. Kubernetes takes the Postgres password from the `pgpassword` secret (`make create-secret`).

`server/` and `worker/` are built as independent images with no shared package, so `logger.js` (one JSON object per line, which the logging stack collects) is duplicated in each. Use it in place of `console.log`.

Kafka runs as a single KRaft broker with no persistent storage and an auto-created topic. The Kubernetes manifest sets one partition, so extra worker replicas would sit idle.

## Deployment

`.github/workflows/ci.yml` runs on `main`/`master`: client tests, then `make publish-amd64` (linux/amd64 images to Docker Hub, also tagged with the commit SHA), then copies `k8s/` and `Makefile` to an EC2 k3s node and runs `make ci-deploy`. Pull requests run only the tests. A merge to `main` therefore deploys to production.

The Makefile lists manifests and services explicitly:

- A new manifest goes into both the `deploy` and `ci-deploy` targets.
- A new service also goes into `build`, `push`, `publish-amd64`, `rollout` and the SHA-tagging loop in the workflow.

The other deployment path is `docker-compose.prod.yml` on a single EC2 instance. `Dockerrun.aws.json` is a leftover Elastic Beanstalk definition without NestJS or Kafka. `AWS-DEPLOY.md` and `AWS-K3S-DEPLOY.md` are gitignored, so they may be missing from a clone.

Dev and production images use Node 16. The old react-scripts fails on Node 17+ with `ERR_OSSL_EVP_UNSUPPORTED`.
