# Vector store lives in its own svc-pgvector repo, not embedded in svc-litellm

## Status

accepted

## Context

We want self-hosted vector storage for RAG. LiteLLM's `vector_store_registry`
needs an OpenAI-compatible **connector** (BerriAI's `litellm-pgvector`, a FastAPI
service over Postgres+pgvector) — it cannot talk to a bare pgvector DB over SQL.
So "adding pgvector" is really "running the connector + a pgvector DB"
regardless of where they live. The consumers are **both** LiteLLM RAG **and**
direct SDK experiments hitting the same OpenAI Vector Stores API.

Two options were on the table:

1. **Embed** the connector (+ a pgvector DB, or pgvector on litellm's existing
   db) into `svc-litellm`'s compose.
2. **Separate** `svc-pgvector` blueprint repo owning the connector and its DB.

## Decision

Create a separate **svc-pgvector** blueprint repo. Its stack:

- **pgvector** — `pgvector/pgvector` DB, private (`internal` network, no host
  ports, own volume + memory limit), exclusively the connector's. Mirrors
  svc-litellm's db convention.
- **connector** — BerriAI `litellm-pgvector`, **vendored as source under
  `connector/` and built locally** (`build: ./connector`), listening on `:8000`.
  On `dokploy-network` + `internal`. Exposed publicly via **Traefik labels** at
  its own `${SERVICE_DOMAIN}` (so off-cluster SDK apps reach it), guarded by
  `SERVER_API_KEY`. Computes embeddings via `EMBEDDING__BASE_URL=http://litellm:4000`
  (provider keys + token metering stay centralised in LiteLLM; cf. svc-tokmeter).

  *Pin mechanism (revised during setup):* the original plan was to pin a
  prebuilt image by `@sha256` digest, but **no public image exists** —
  `ghcr.io/berriai/litellm-pgvector` is not pullable (403). So we vendor the
  source pinned to upstream commit `b553f84` (`connector/VENDOR.md`) and build
  it. Two minimal vendor patches: an `entrypoint.sh` that ensures the `vector`
  extension + Prisma schema on first boot (upstream does neither, so a fresh DB
  500s), and the matching `Dockerfile` `ENTRYPOINT`.

**svc-litellm is not modified.** The Vector Store is registered in the LiteLLM
**Admin UI** (persisted in Postgres), exactly like providers/models — keeping
the baked `config.yaml` to "cache only".

## Considered options

- **Embed in svc-litellm** — rejected. Both LiteLLM and SDK apps consume the
  store, so a shared independent boundary fits better; embedding would force SDK
  apps through (or around) the litellm stack and bloat one repo with two
  concerns.
- **pgvector on litellm's existing Postgres** — rejected. svc-litellm's CLAUDE.md
  declares that Postgres "exclusively LiteLLM's"; sharing it breaks the
  one-service-owns-its-db convention.
- **Reuse svc-supabase's Postgres** (ships pgvector) — rejected. Hard-couples
  svc-pgvector to svc-supabase and leans on its public DB; same convention break.

## Consequences

- **Runtime cycle, not a deadlock:** connector → litellm (embeddings) and
  litellm → connector (RAG search). Different endpoints, lazy calls, both on
  `dokploy-network`. But the "raise svc-pgvector fully independently" goal is
  only partial — embeddings still need LiteLLM up.
- **We now own a fork.** Vendored source is pinned by commit and reproducible,
  but upstream fixes don't arrive automatically — re-sync is the manual procedure
  in `connector/VENDOR.md`, re-applying our two patches.
- **Embedding dimension is fixed at 1536** by `connector/prisma/schema.prisma`
  (`vector(1536)`). `EMBEDDING__DIMENSIONS` must stay 1536 unless that schema is
  edited — a change vendoring makes possible.
- A second public surface to secure: the connector's `SERVER_API_KEY` is the
  only thing between the internet and the vector store.
