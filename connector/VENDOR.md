# Vendored connector

This directory is **vendored upstream source**, not our code.

- **Upstream:** https://github.com/BerriAI/litellm-pgvector
- **Pinned commit:** `b553f84a32f580b4303297df5567f25912b59d93` (2025-12-22)
- **Why vendored:** upstream publishes no public image (`ghcr.io/berriai/...`
  is not pullable), so we build from source. See `../docs/adr/0001`.

## Our patches (keep minimal; re-apply on re-sync)

1. **`entrypoint.sh`** (new file) — makes first boot self-contained: waits for
   the DB, `CREATE EXTENSION IF NOT EXISTS vector`, `prisma db push`, then
   `exec uvicorn`. Upstream does none of this, so a fresh DB 500s.
2. **`Dockerfile`** — replaced the final `CMD [uvicorn ...]` with
   `ENTRYPOINT ["./entrypoint.sh"]` (+ `chmod +x`). Everything above is upstream.

## Gotchas

- **Port is `8000`**, hardcoded in the image (uvicorn CMD + `EXPOSE`). The
  `PORT` env is informational; changing it does not move the listening port.
- **Embedding dimension is hardcoded** to `vector(1536)` in
  `prisma/schema.prisma`. `EMBEDDING__DIMENSIONS` must be `1536`, or edit the
  schema here to match a different model.

## Re-syncing to a newer upstream commit

```sh
SHA=<new-commit>
base="https://raw.githubusercontent.com/BerriAI/litellm-pgvector/$SHA"
for f in Dockerfile main.py config.py embedding_service.py models.py \
         requirements.txt LICENSE prisma/schema.prisma; do
  curl -fsSL "$base/$f" -o "$f"
done
# then re-apply the two patches above and bump the SHA in this file + ADR-0001.
```
