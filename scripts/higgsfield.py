#!/usr/bin/env python3
"""Minimal Higgsfield API client (stdlib only). See references/higgsfield-api.md."""
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

BASE = "https://api.higgsfield.ai"
DEFAULT_MODEL = "higgsfield-ai/soul/v2/standard"
TERMINAL = {"completed", "failed", "nsfw", "canceled"}


def load_env():
    env = Path(__file__).resolve().parent.parent / ".env"
    if env.exists():
        for line in env.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def auth_header():
    key = os.environ.get("HF_KEY")
    if not key:
        kid, secret = os.environ.get("HF_API_KEY_ID"), os.environ.get("HF_API_KEY_SECRET")
        if kid and secret:
            key = f"{kid}:{secret}"
    if not key:
        # In a Claude cloud session a network secret injects the real header; send a placeholder.
        key = "placeholder:placeholder"
    return f"Key {key}"


def call(method, path, body=None, idempotency_key=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method)
    req.add_header("Authorization", auth_header())
    req.add_header("Accept", "application/json")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    if idempotency_key:
        req.add_header("Idempotency-Key", idempotency_key)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read().decode()
            return r.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, {"raw": raw}


def check():
    code, body = call("GET", f"/requests/{uuid.uuid4()}/status")
    if code in (401, 403):
        print(f"FAIL: key rejected ({code}): {body}")
        return 1
    print(f"OK: key accepted (HTTP {code} on dummy request, expected 404/422)")
    return 0


def submit(model, args):
    code, body = call("POST", "/" + model.strip("/"), args, idempotency_key=str(uuid.uuid4()))
    print(json.dumps(body, indent=2))
    return code, body


def wait(request_id, every=3, timeout=600):
    start = time.time()
    while time.time() - start < timeout:
        code, body = call("GET", f"/requests/{request_id}/status")
        status = body.get("status")
        print(f"  status: {status}", file=sys.stderr)
        if status in TERMINAL or code >= 400:
            return body
        time.sleep(every)
    return {"status": "timeout", "request_id": request_id}


def main(argv):
    load_env()
    if len(argv) < 2:
        print(__doc__ + "\nUsage: check | generate <prompt> | submit <model> <json> | status <id> | cancel <id>")
        return 1
    cmd = argv[1]
    if cmd == "check":
        return check()
    if cmd == "generate":
        code, body = submit(DEFAULT_MODEL, {"prompt": " ".join(argv[2:])})
        if code >= 400 or "request_id" not in body:
            return 1
        result = wait(body["request_id"])
        print(json.dumps(result, indent=2))
        return 0 if result.get("status") == "completed" else 1
    if cmd == "submit":
        code, _ = submit(argv[2], json.loads(argv[3]) if len(argv) > 3 else {})
        return 0 if code < 400 else 1
    if cmd == "status":
        code, body = call("GET", f"/requests/{argv[2]}/status")
    elif cmd == "cancel":
        code, body = call("POST", f"/requests/{argv[2]}/cancel")
    else:
        print(f"Unknown command: {cmd}")
        return 1
    print(json.dumps(body, indent=2))
    return 0 if code < 400 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
