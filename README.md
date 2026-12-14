# Multi-Container Fibonacci App

A Fibonacci calculator split into several services. You can run it locally with Docker Compose, or on Kubernetes (minikube, or k3s on AWS).

## How it works

| Folder | What it does |
|--------|--------------|
| `client/` | React web app |
| `server/` | Express API: accepts numbers and returns results |
| `worker/` | Calculates the Fibonacci numbers |
| `nestjs-server/` | NestJS API: lists stored numbers and manages notes |
| `nginx/` | Routes requests in Docker Compose |
| `k8s/` | Helm chart (`chart/`) with values for dev, staging and prod, plus logging config |

When you submit a number:

1. The API saves it in Postgres and writes a placeholder in Redis.
2. The API sends a job to the Kafka topic `fibonacci-jobs`.
3. The worker picks up the job, calculates the result and saves it in Redis.
4. The web app reads the result from Redis through the API.

The largest number you can submit is 40.

### URLs

| Path | Goes to |
|------|---------|
| `/` | Web app |
| `/api/*` | Express API |
| `/api/nest/*` | NestJS API (`/api/nest/values`, `/api/nest/notes`) |

## Run locally with Docker Compose

This is the best option for development, because code changes reload automatically. You need Docker with Docker Compose.

```bash
docker compose up --build
```

Open **http://localhost:3050**. Ignore the `172.x.x.x` address printed in the client logs, which only works inside Docker.

```bash
docker compose logs api     # view logs (also: client, worker, nest-api)
docker compose down         # stop
docker compose down -v      # stop and delete all data
```

## Run on Kubernetes (minikube)

You need Docker, kubectl, minikube, Helm 3.17 or newer and Make.

```bash
make setup
```

This starts minikube, deploys everything and opens **http://localhost:8080**. On a Mac, use this address rather than the minikube IP.

`make setup` runs the published Docker Hub images. To run your own code instead:

```bash
make deploy-local
```

### Common commands

| Command | What it does |
|---------|--------------|
| `make help` | List all commands |
| `make status` | Show pods and services |
| `make tunnel` | Make the app available on port 8080 (keep the terminal open) |
| `make logs-server` | View API logs (also: `logs-client`, `logs-worker`, `logs-nestjs`, `logs-postgres`) |
| `make rebuild-client` | Rebuild and redeploy the web app (also: `rebuild-nestjs`) |
| `make delete-all` | Remove everything, including the database password |

The database password defaults to `postgres_password`. To change it, set it before the database is first created:

```bash
make setup PGPASSWORD=mysecret
```

### Autoscaling

On Kubernetes, the Express API, the NestJS API and the worker add pods when CPU use rises and remove them again a few minutes after it falls. The limits are under `autoscaling` in [values.yaml](./k8s/chart/values.yaml), with production overrides in `values-prod.yaml`.

```bash
kubectl get hpa -w
```

### Logs in Grafana (optional)

See [k8s/logging/README.md](./k8s/logging/README.md).

## Deploy to AWS

**Automatic:** every push to `main` runs the tests, publishes the Docker images, deploys them to staging and then deploys the same images to production ([workflow](./.github/workflows/ci.yml)). Each environment is its own k3s cluster on EC2.

| Environment | Where | Deployed by |
|---|---|---|
| dev | your machine (Compose or minikube) | `make deploy-local` |
| staging | second EC2 server | the workflow |
| production | existing EC2 server | the workflow, after staging |

Before the first run:

1. Install Helm 3.17 or newer on the production server and on a new staging server, and create the staging secret there: `make create-secret PGPASSWORD=...`
2. In GitHub, add the `STAGING_EC2_HOST` and `STAGING_EC2_SSH_KEY` secrets.
3. To approve production releases by hand, add required reviewers to the `production` environment.

**Manual, on one EC2 instance with Docker Compose:**

```bash
export PGPASSWORD='your-strong-password'
docker compose -f docker-compose.prod.yml up -d --build
```

The app runs on port 80.

Longer setup guides are in `AWS-K3S-DEPLOY.md` and `AWS-DEPLOY.md`. These two files are kept locally and are not in Git.

## Troubleshooting

**The page keeps loading.** Usually the API or database is down.

```bash
docker compose logs api                    # Docker Compose
make status && make logs-server            # Kubernetes
```

**Postgres shows `CrashLoopBackOff`.** This command fixes it, but **deletes all database data**:

```bash
make fix-postgres
```

**`connection refused` from a `make` command.** The cluster is not running. Start it with `make start-minikube`.

**`ERR_OSSL_EVP_UNSUPPORTED`.** The web app needs Node 16. The Dockerfiles already use it.

---

Based on Stephen Grider's Docker and Kubernetes course.
