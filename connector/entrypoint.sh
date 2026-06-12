#!/bin/sh
# ── svc-pgvector vendor patch ────────────────────────────────────────────────
# Upstream litellm-pgvector neither enables the pgvector extension nor applies
# the Prisma schema, and its CMD launches uvicorn directly — so a fresh database
# has no `vector` extension and no `vector_stores`/`embeddings` tables, and the
# service 500s on first use. This entrypoint makes first boot self-contained.
# Idempotent: safe on every container start. See VENDOR.md.
set -e

echo "[entrypoint] waiting for database..."
until pg_isready -d "$DATABASE_URL" >/dev/null 2>&1; do
  sleep 1
done

echo "[entrypoint] ensuring pgvector extension..."
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c 'CREATE EXTENSION IF NOT EXISTS vector;'

echo "[entrypoint] applying Prisma schema (db push)..."
# schema.prisma hardcodes vector(1536); EMBEDDING__DIMENSIONS must match (1536).
prisma db push --skip-generate --accept-data-loss

echo "[entrypoint] starting uvicorn on :8000"
exec uvicorn main:app --host 0.0.0.0 --port 8000
