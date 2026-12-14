# Architecture: what runs behind the scenes

## 1. The big picture (Kubernetes)

Each box is something actually running. Solid arrows show who calls whom.

```mermaid
flowchart TB
    browser["Your browser"]

    subgraph cluster["Kubernetes cluster"]
        ingress["Ingress controller (nginx)<br/>the front door"]

        subgraph app["Application pods"]
            client["client x3<br/>nginx serving the React files<br/>:3000"]
            server["server x3<br/>Express API<br/>:5000"]
            nest["nestjs x1<br/>NestJS API<br/>:3001"]
            worker["worker x1<br/>calculates Fibonacci"]
        end

        subgraph data["Data pods"]
            kafka["kafka x1<br/>job queue<br/>:9092"]
            redis["redis x1<br/>results<br/>:6379"]
            postgres["postgres x1<br/>submitted numbers and notes<br/>:5432"]
        end

        disk[("Disk (PVC 2Gi)")]
    end

    browser --> ingress
    ingress -- "/" --> client
    ingress -- "/api/*" --> server
    ingress -- "/api/nest/*" --> nest

    server -- "add job" --> kafka
    kafka -- "deliver job" --> worker
    worker -- "save result" --> redis
    server -- "placeholder, read results" --> redis
    server -- "save and list numbers" --> postgres
    nest -- "list numbers, manage notes" --> postgres
    postgres --- disk
```

Only Postgres has a disk. If the Redis or Kafka pod restarts, calculated results and waiting jobs are lost.

## 2. What happens when you click "Calculate"

```mermaid
sequenceDiagram
    actor U as Browser
    participant A as Express API
    participant R as Redis
    participant P as Postgres
    participant K as Kafka
    participant W as Worker

    U->>A: POST /api/values (index 10)
    A->>R: write "Nothing yet!" for 10
    A->>P: insert 10
    A->>K: add job to fibonacci-jobs
    A-->>U: working: true

    Note over U,A: The browser does not wait for the answer

    K->>W: deliver job
    W->>W: calculate fib(10)
    W->>R: replace "Nothing yet!" with 89

    loop every 2 seconds
        U->>A: GET /api/values/current
        A->>R: read all results
        A-->>U: results, including 10 = 89
    end
```

The API answers straight away and the worker does the slow part later. That is why a result can show `Nothing yet!` for a moment.

## 3. Where data lives

| Store | What is in it | Written by | Read by |
|-------|---------------|------------|---------|
| Postgres table `values` | Every number submitted | Express | Express, NestJS |
| Postgres table `notes` | Notes | NestJS | NestJS |
| Redis hash `values` | Number and its result | Express (placeholder), worker (result) | Express |
| Kafka topic `fibonacci-jobs` | Jobs for the worker | Express | Worker |

## 4. Running locally with Docker Compose

The services are the same, with these differences:

| | Docker Compose | Kubernetes |
|---|---|---|
| Front door | `nginx` container on http://localhost:3050 | Ingress controller (minikube: http://localhost:8080) |
| Web app | React dev server with live reload | Built files served by nginx |
| Copies | One of each | 3 client, 3 server, 1 of the rest |
| Express service name | `api` | `server` |
| NestJS service name | `nest-api` | `nestjs` |

## 5. Logging (optional, Kubernetes only)

Installed separately with `make logging-install`.

```mermaid
flowchart LR
    pods["All pods<br/>print logs"] --> fb["Fluent Bit<br/>collects"]
    fb --> loki["Loki<br/>stores"]
    loki --> grafana["Grafana<br/>http://localhost:8080/grafana"]
```
