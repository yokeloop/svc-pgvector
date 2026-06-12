# CLAUDE.md

Guidance for Claude Code working in this repository.

## What this repo is

`svc-pgvector` — a **deployment blueprint** (not application source) for a
self-hosted vector store, stamped from `template-service` and deployed from git
by [Dokploy](https://dokploy.com). It serves **one OpenAI-compatible Vector
Stores API**, consumed by **both** LiteLLM RAG and direct SDK apps.

The stack (`docker-compose.yml`): `connector` (BerriAI `litellm-pgvector`, a
FastAPI service **vendored under `connector/` and built locally** — no public
image exists; see `connector/VENDOR.md`) + `db` (`pgvector/pgvector`, Postgres +
the `vector` extension). The connector is env-driven; its config is env vars,
not baked files.

**Read `CONTEXT.md` first** for the glossary — "pgvector" means three different
things (the DB, the connector, and LiteLLM's Vector Store pointer), and mixing
them up is the main way to get confused here. The shape of this repo and why it
is separate from `svc-litellm` is recorded in `docs/adr/0001`.

## Architecture: the two-layer model

- **Layer 1 — the blueprint (this repo):** machine-agnostic. *What the service
  is* — images, container port, env var names, resource caps, networks.
- **Layer 2 — per-machine wiring (Dokploy only, never git):** *where/how* it
  runs — the real domain, secrets, the LiteLLM URL, tuned limits.

The seam is `${VAR}` references in `docker-compose.yml`, supplied by Dokploy →
Environment. `.env.example` documents the names; real values never enter git.

## How it fits with svc-litellm (runtime cycle, not a deadlock)

- `connector` → **litellm** for embeddings (`EMBEDDING__BASE_URL`, in-cluster
  `http://litellm:4000`). So **litellm must be up** for ingest/query.
- **litellm** → `connector` for RAG search, via a **Vector Store registered in
  the LiteLLM Admin UI** (persisted in litellm's Postgres) — `svc-litellm` is
  **not** modified to add this.
- Different endpoints, lazy calls, both on `dokploy-network` → no boot-order
  deadlock.

## Hard conventions (constraints, not preferences)

- **HTTP is exposed only via Traefik labels**, never a `ports:` mapping. The
  `connector` joins `dokploy-network`; Traefik routes `${SERVICE_DOMAIN}` →
  `:8000`. Use **one** routing method — these labels, **not** the Dokploy
  Domains tab (it guesses port 3000 → duplicate routers / 502).
- **No host ports at all.** `db` is exclusively the connector's and stays
  private to the stack — no `ports:`. The connector reaches it as `db:5432` over
  `internal`; for manual access use `docker exec <db> psql ...`. (A
  Docker-published port DNATs straight past the host firewall.)
- **Pin images** — never `:latest`. The connector has **no public image**, so
  it is **vendored from source at a pinned commit** and built locally
  (`connector/VENDOR.md`); upgrades are a deliberate re-sync. `db` uses a
  versioned `pgvector/pgvector` tag (`0.8.0-pg16`), not the rolling `pg16`.
- **The public surface is guarded only by `SERVER_API_KEY`.** Treat it as a real
  secret; it is the one thing between the internet and the store.
- **Nothing machine-specific in git** — domain, secrets, the litellm URL, limits
  all come from `${VAR}` in Dokploy.
- **Network split:** `connector` → `dokploy-network` + `internal`; `db` →
  `internal` only (off `dokploy-network`, so Traefik can't reach it).
- **Memory limits matter** — the host has no swap. Tune `connector`/`db`, don't
  drop them.

## Internal access from sibling services

Other `svc-*` on `dokploy-network` reach the connector in-cluster at
`http://${SERVICE_NAME}:8000` (e.g. `http://pgvector:8000`) — no public HTTPS
round-trip needed.

## Validating changes

```sh
docker compose config    # resolves ${VAR}; confirm there are NO ports: entries
```

After deploy, verify only `443` (the connector via Traefik) is public — no host
port for Postgres. Then register the Vector Store in the LiteLLM Admin UI
("Attached Knowledge Bases (RAG)") pointing at this connector. See `README.md`.
