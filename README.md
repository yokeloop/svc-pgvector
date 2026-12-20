# svc-pgvector

A **self-hosted vector store** deployment blueprint for
[Dokploy](https://dokploy.com): Postgres + `pgvector` behind BerriAI's
`litellm-pgvector` **connector**, which exposes an **OpenAI-compatible Vector
Stores API**. One API, two consumers — **LiteLLM RAG** and **direct SDK apps**.

> Two-layer model: this repo is the machine-agnostic **blueprint**
> (`docker-compose.yml`, `${VAR}`-driven). The per-machine wiring — domain,
> secrets, the LiteLLM URL, limits — lives only in this machine's Dokploy, never
> in git.

See [`CONTEXT.md`](CONTEXT.md) for the glossary (pgvector ≠ connector ≠ Vector
Store) and [`docs/adr/0001`](docs/adr/0001-separate-svc-pgvector-not-embedded-in-litellm.md)
for why this is its own repo instead of being folded into `svc-litellm`.

## Stack

```
connector  build ./connector  (FastAPI, OpenAI Vector Stores API, :8000)
   │  vendored from BerriAI/litellm-pgvector @ b553f84 (no public image) — see connector/VENDOR.md
   │  public via Traefik (HTTPS, ${SERVICE_DOMAIN}) — guarded by SERVER_API_KEY
   │  embeddings → LiteLLM proxy (${EMBEDDING_BASE_URL})
   └─ db  pgvector/pgvector:0.8.0-pg16  (Postgres + vector ext, private to the stack, no host port)
```

The connector takes all config from env. On first boot `connector/entrypoint.sh`
enables the `vector` extension and applies the Prisma schema, so a fresh DB works
with no manual setup.

## Environment

Documented in `.env.example`; real values go in **Dokploy → Environment**.
Required: `SERVICE_DOMAIN`, `SERVICE_NAME`, `POSTGRES_USER/DB/PASSWORD`,
`SERVER_API_KEY`, `EMBEDDING_MODEL/BASE_URL/API_KEY/DIMENSIONS`. Secrets
(`POSTGRES_PASSWORD`, `SERVER_API_KEY`, `EMBEDDING_API_KEY`) are set in Dokploy
only.

`EMBEDDING_DIMENSIONS` **must** match `EMBEDDING_MODEL` (e.g.
`text-embedding-3-small` → `1536`). `EMBEDDING_BASE_URL` points at the LiteLLM
proxy (in-cluster `http://litellm:4000`); **litellm must be up** for ingest and
query.

## The connector is vendored (no public image)

`ghcr.io/berriai/litellm-pgvector` is not pullable, so the connector source is
**vendored under `connector/`** pinned to upstream commit `b553f84` and built via
`build: ./connector`. To bump it, follow the re-sync steps in
[`connector/VENDOR.md`](connector/VENDOR.md). Nothing to pin before deploy — the
build is reproducible from the committed source.

## Deploy on Dokploy

1. **Create → Compose** service in a project.
2. **Source** = this repo, **Branch** `main`, **Compose Path**
   `docker-compose.yml`.
3. **Environment** = the vars from `.env.example` with real values (incl.
   `SERVICE_DOMAIN`, `SERVICE_NAME`, secrets). Do **not** use the Domains tab.
4. **Deploy.** Traefik routes the domain and issues a Let's Encrypt cert in
   ~30–60s. Auto-deploy on push is on by default.

## Wire it into LiteLLM

In the **LiteLLM Admin UI**, register a **Vector Store / Knowledge Base** ("Attached
Knowledge Bases (RAG)") pointing at this connector
(`custom_llm_provider: openai`, `api_base: http://<SERVICE_NAME>:8000`,
`api_key:` the connector's `SERVER_API_KEY`). It persists in litellm's Postgres
— `svc-litellm` is not modified. Attach it to a model to get automatic RAG.

## Checklist

- [ ] Connector source vendored at a pinned commit; `pgvector/pgvector` on a
      versioned tag (`0.8.0-pg16`).
- [ ] `docker compose config` clean; **no `ports:`** anywhere.
- [ ] `SERVER_API_KEY` + `POSTGRES_PASSWORD` are strong, set in Dokploy only.
- [ ] `EMBEDDING_DIMENSIONS` = `1536` (hardcoded in `connector/prisma/schema.prisma`).
- [ ] Deployed; only `443` public (no Postgres host port); Vector Store
      registered in the LiteLLM UI.

The code in `connector/` is vendored from BerriAI/litellm-pgvector and keeps its own license, see `connector/LICENSE`.
