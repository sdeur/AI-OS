# Higgsfield API

Researched 2026-12-20 from [docs.higgsfield.ai](https://docs.higgsfield.ai/docs/index.md). Re-check the docs if a call starts failing.

## Auth

- Create keys at [console.higgsfield.ai](https://console.higgsfield.ai). Each key has a **key ID** and a **secret**.
- Header: `Authorization: Key <KEY_ID>:<KEY_SECRET>`
- Legacy headers `hf-api-key` / `hf-secret` still work. Don't use them for new stuff.
- Server-side only. Never in browser or mobile code. Never committed.

## Where the key lives

| Where you run it | How |
|---|---|
| Local machine | `.env` in repo root (gitignored): `HF_API_KEY_ID=...` and `HF_API_KEY_SECRET=...`, or `HF_KEY=id:secret` |
| Claude cloud session | Project settings > Cloud environment > Network secrets for `api.higgsfield.ai`, plus `api.higgsfield.ai` on the network allowlist |

## Base URL

`https://api.higgsfield.ai`

## Core flow (async queue)

1. **Submit** `POST /{model_id}` with JSON body (model arguments, e.g. `{"prompt": "..."}`).
   Headers: `Authorization`, `Content-Type: application/json`, optional `Idempotency-Key` (reuse it on retry after a timeout).
   Returns `status: "queued"`, `request_id`, `status_url`, `cancel_url`.
2. **Poll** `GET /requests/{request_id}/status` until terminal.
3. **Terminal statuses:** `completed`, `failed`, `nsfw`, `canceled`.
   Completed image jobs return `images[].url`. Video jobs return a video URL.
4. **Cancel** `POST /requests/{request_id}/cancel` (only while queued).

## Known model IDs

- `higgsfield-ai/soul/v2/standard` (text to image)
- `higgsfield/genjutsu/motion-transfer/v1.0` (motion transfer)
- More on the model pages in the docs (Hailuo 2.3, Grok Imagine Video 1.5, etc). Each page lists its exact ID and arguments.

## Python SDK (optional)

```bash
pip install higgsfield-client
export HF_KEY="<id>:<secret>"
```

```python
import higgsfield_client
result = higgsfield_client.subscribe(
    "higgsfield-ai/soul/v2/standard",
    arguments={"prompt": "..."},
)
print(result["images"][0]["url"])
```

`subscribe` waits for the result. `submit` returns a controller for manual polling/cancel. `upload_file` / `upload_image` push input files.

## Our script

`scripts/higgsfield.py` (stdlib only, no installs):

```bash
python3 scripts/higgsfield.py check                       # verify the key works (no credits spent)
python3 scripts/higgsfield.py generate "a red fox at dawn"  # soul/v2/standard, waits, prints URLs
python3 scripts/higgsfield.py submit <model_id> '{"prompt":"..."}'
python3 scripts/higgsfield.py status <request_id>
python3 scripts/higgsfield.py cancel <request_id>
```

## Gotchas

- There's no documented "who am I" or credits endpoint. `check` calls status on a dummy request ID: 401/403 = bad key, 404/422 = key accepted.
- Generation spends credits. Confirm before batch runs.
- Verified 2026-12-21: `generate` with prompt only on `higgsfield-ai/soul/v2/standard` returned 1 image in about 30s.
- Output images are hosted on a CloudFront domain (`*.cloudfront.net`). Links expire after about 7 days (`expires_at`). To download them in cloud sessions, that host must be on the network allowlist.
- Per the OpenAPI spec, Soul (v1 `higgsfield-ai/soul/standard`) takes `num_images` (1-4), `resolution` (`2K`/`4K`), and `aspect_ratio`. The spec isn't a full catalog, so check each model's page.
