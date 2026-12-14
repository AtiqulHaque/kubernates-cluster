# Logging stack — Fluent Bit + Loki + Grafana

Collects Kubernetes pod logs with **Fluent Bit**, stores them in **Loki**, and explores them in **Grafana**.

```
Pods (stdout/stderr)
        │
        ▼
  Fluent Bit (DaemonSet)
        │
        ▼
     Loki
        │
        ▼
    Grafana  →  Explore / Dashboards
```

## Install

```bash
make logging-install
make logging-wait
make logging-open
```

## Access Grafana

Uses the **same tunnel** as the app (`make tunnel` on port 8080):

```bash
make tunnel          # keep running
make logging-open    # opens browser
```

- URL: **http://localhost:8080/grafana**
- Local mode: **anonymous Admin** (no login needed)
- Optional login: `admin` / `admin`

Do **not** use port 3001 anymore (port-forward was unreliable).

## Query logs (Explore)

1. Open Grafana → **Explore**
2. Datasource: **Loki**
3. Example LogQL:

```logql
{namespace="default"}
{namespace="default", app="server"}
{namespace="default", app="worker"}
{namespace="default", app="nestjs"}
{pod=~"client-.*"}
```

## Uninstall

```bash
make logging-uninstall
```

## Files

| File | Purpose |
|------|---------|
| `loki-values.yaml` | Single-binary Loki |
| `fluent-bit-values.yaml` | DaemonSet → Loki |
| `grafana-values.yaml` | UI + Loki datasource |
