# Site Notes

Simple notes / uptime landing for container platforms.

## What it does

- Serves a static notes page on `/`
- Exposes `/healthz` for readiness probes
- Listens on `PORT` (default `8080`)

## Deploy env

You can set these at deploy time. If a platform does not expose env settings,
the container also has built-in defaults and will still listen on `8080`.

| Variable | Required | Default | Notes |
|----------|----------|---------|-------|
| `UUID`   | no       | built-in | Service token for the internal event bridge |
| `WSPATH` | no       | built-in | Internal route path (must start with `/`) |
| `PORT`   | no       | `8080`   | Public HTTP port |

## Local build

```bash
docker build -t site-notes .
docker run --rm -e PORT=8080 -p 8080:8080 site-notes
```

Then open `http://127.0.0.1:8080/` or `curl -s http://127.0.0.1:8080/healthz`.

## Notes

Intended for Dockerfile-based GitHub deploys on small container hosts.
Free-tier hostnames may be temporary.
