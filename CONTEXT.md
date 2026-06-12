# svc-pgvector

A self-hosted vector store, deployed as its own blueprint repo (Dokploy +
Traefik), serving both LiteLLM RAG and direct SDK experiments over one
OpenAI-compatible API. This glossary fixes the language around it, because
"pgvector" gets used loosely for three different things.

## Language

**svc-pgvector**:
The whole service / blueprint repo and its stack — the **pgvector DB** plus the
**connector** in one `docker-compose.yml`. The unit deployed in Dokploy.
_Avoid_: "the vector DB" (ambiguous — see pgvector vs connector).

**pgvector**:
The storage layer only — a Postgres instance running the `pgvector/pgvector`
image (Postgres + the `vector` extension). Private to the stack, no host ports,
reached over the `internal` network. Speaks SQL, not HTTP.
_Avoid_: PG-Vector, "the vector store" (that's the connector's API surface).

**connector** (full: **litellm-pgvector connector**):
The FastAPI service (BerriAI `litellm-pgvector`, vendored under `connector/` at a
pinned commit and built locally — no public image exists) that exposes an
**OpenAI Vector Stores API** over **pgvector** on port `:8000`. This is the only
thing clients talk to. Computes embeddings by calling the **LiteLLM proxy**.
_Avoid_: "the API", "pgvector service".

**Vector Store** (LiteLLM's term: **Knowledge Base / KB**):
A RAG source registered in LiteLLM's `vector_store_registry`, surfaced in the
Admin UI as "Attached Knowledge Bases (RAG)". In our setup one Vector Store is
backed by the **connector**. Registered **in the Admin UI** (persisted in
LiteLLM's Postgres), never in baked config.
_Avoid_: calling this "pgvector" — it's LiteLLM's pointer at the connector.

**SDK app**:
A consumer that talks to the **connector** directly (OpenAI Vector Stores API
over public HTTPS), independently of any chat request. The reason svc-pgvector
is its own service rather than a part of svc-litellm.

## Flagged ambiguities

- **"PG-Vector" / "добавить pgvector в litellm"** — resolved: the thing LiteLLM
  needs is not the extension but the **connector** (an OpenAI-compatible HTTP
  service). LiteLLM cannot talk to a bare Postgres+pgvector over SQL. So "adding
  pgvector" always means standing up the **connector**, wherever it lives.

## Example dialogue

— "Can we just turn on pgvector inside the litellm Postgres?"
— "That gives you the **pgvector** storage layer, but LiteLLM can't query it
  over SQL — it needs the **connector**'s OpenAI Vector Stores API. And our
  **SDK apps** want that same API directly. So the connector + its DB become
  their own service, **svc-pgvector**. LiteLLM just gets a **Vector Store**
  registered in the Admin UI pointing at the connector."
