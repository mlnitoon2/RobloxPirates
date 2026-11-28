"""Resumable Roblox Open Cloud image/audio uploader.

Dry run by default. Only upload assets you are authorized to use.
A successful HTTP operation does not guarantee moderation or experience permissions.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import time

import requests

BASE = "https://apis.roblox.com/assets/v1/"
TYPES = {
    ".png": ("Image", "image/png"),
    ".jpg": ("Image", "image/jpeg"),
    ".jpeg": ("Image", "image/jpeg"),
    ".wav": ("Audio", "audio/wav"),
    ".mp3": ("Audio", "audio/mpeg"),
    ".ogg": ("Audio", "audio/ogg"),
    ".flac": ("Audio", "audio/flac"),
}


def atomic_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(path.suffix + ".tmp")
    temp.write_text(json.dumps(data, indent=2, sort_keys=True), encoding="utf-8")
    temp.replace(path)


def positive_id(value):
    value = str(value)
    if not value.isdecimal() or int(value) <= 0:
        raise ValueError("Expected a positive numeric ID")
    return value


def read_json(path, default):
    return json.loads(path.read_text(encoding="utf-8-sig")) if path.exists() else default


def http_json(response):
    if not response.ok:
        raise RuntimeError(f"HTTP {response.status_code}: {response.text[:500]}")
    return response.json()


def poll(session, operation):
    if not re.fullmatch(r"operations/[A-Za-z0-9_-]+", operation):
        raise ValueError("Unexpected operation path")
    for _ in range(90):
        response = session.get(BASE + operation, timeout=30)
        if response.status_code == 429:
            time.sleep(15)
            continue
        value = http_json(response)
        if value.get("done"):
            if "error" in value:
                raise RuntimeError(f"Upload operation failed: {value['error']}")
            return positive_id(value["response"]["assetId"])
        time.sleep(2)
    raise TimeoutError("Operation still pending; rerun to resume polling")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=Path("src/upload-files.json"))
    parser.add_argument("--stage", type=Path, default=Path("staging"))
    parser.add_argument("--state", type=Path, default=Path("asset-upload-state.json"))
    parser.add_argument("--ids", type=Path, default=Path("ids.json"))
    owner = parser.add_mutually_exclusive_group(required=True)
    owner.add_argument("--user-id")
    owner.add_argument("--group-id")
    parser.add_argument("--kind", choices=["all", "image", "audio"], default="all")
    parser.add_argument("--max-new", type=int, default=25, help="Maximum new uploads per invocation")
    parser.add_argument("--upload", action="store_true", help="Actually create Roblox assets")
    parser.add_argument("--retry-failed", action="store_true", help="Retry definitive failed operations only")
    args = parser.parse_args()
    if args.max_new < 0:
        parser.error("--max-new must be >=0")
    creator = {"userId" if args.user_id else "groupId": positive_id(args.user_id or args.group_id)}
    mapping = read_json(args.manifest, None)
    if not isinstance(mapping, dict) or not mapping:
        parser.error("Missing or empty upload-files.json; convert or extract the resource pack first")
    stage = args.stage.resolve()
    state = read_json(args.state, {"creator": creator, "files": {}})
    if state.get("creator") != creator:
        parser.error("Checkpoint belongs to another Roblox asset owner; use a separate state file")
    entries = state["files"]
    ids = read_json(args.ids, {})
    if not isinstance(ids, dict):
        parser.error("IDs file must be a JSON object")
    if any(not isinstance(k, str) for k in ids):
        parser.error("Invalid ID keys")
    for k, v in ids.items():
        ids[k] = positive_id(v)
    staged_to_keys = {}
    for logical, staged in mapping.items():
        staged_to_keys.setdefault(staged, []).append(logical)
    planned = []
    problems = []
    for name, keys in sorted(staged_to_keys.items()):
        path = (stage / name).resolve()
        if not path.is_relative_to(stage) or not path.is_file():
            problems.append(f"Missing or invalid file: {name}")
            continue
        info = TYPES.get(path.suffix.lower())
        if info is None:
            problems.append(f"Unsupported file format: {name}")
            continue
        if path.stat().st_size > 20 * 1024 * 1024:
            problems.append(f"Too large: {name}")
            continue
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        planned.append((name, path, info, digest, keys))
    if problems:
        print("\n".join(problems), file=sys.stderr)
    print(f"{len(mapping)} logical paths; {len(planned)} valid staged files; {len(problems)} missing/invalid.")
    if not args.upload:
        counts = {}
        for _, _, (kind, _), _, _ in planned:
            counts[kind] = counts.get(kind, 0) + 1
        print("Dry run:", counts, "No assets created. Add --upload to proceed.")
        return 1 if problems else 0
    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        parser.error("Set ROBLOX_API_KEY in your local terminal")
    session = requests.Session()
    session.headers["x-api-key"] = key
    created = 0
    failures = 0
    # Deduplicate byte-identical files of the same kind; aliases map to the same ID.
    for name, path, (kind, mime), digest, keys in planned:
        if args.kind != "all" and kind.lower() != args.kind:
            continue
        state_key = kind + ":" + digest
        record = entries.get(state_key)
        known = {ids[k] for k in [name, *keys] if k in ids}
        if len(known) > 1:
            print("Conflicting existing IDs:", name, file=sys.stderr)
            failures += 1
            continue
        if known and not record:
            record = {"assetId": known.pop()}
            entries[state_key] = record
        if record and record.get("assetId"):
            asset_id = positive_id(record["assetId"])
        else:
            if record and record.get("status") == "submitting":
                print("Uncertain prior POST; inspect Creator Dashboard before clearing checkpoint:", name)
                failures += 1
                continue
            if record and record.get("status") == "failed":
                if not args.retry_failed:
                    failures += 1
                    continue
                record = None
            try:
                if not record or not record.get("operation"):
                    if created >= args.max_new:
                        continue
                    data = {
                        "assetType": kind,
                        "displayName": re.sub(r"[^A-Za-z0-9 _-]", "_", path.stem)[:50] or "Asset",
                        "description": "Authorized game resource",
                        "creationContext": {"creator": creator},
                    }
                    # Write first so network errors cannot silently produce duplicate uploads.
                    entries[state_key] = {"status": "submitting", "file": name}
                    atomic_json(args.state, state)
                    with path.open("rb") as stream:
                        response = session.post(
                            BASE + "assets",
                            files={
                                "request": (None, json.dumps(data), "application/json"),
                                "fileContent": (path.name, stream, mime),
                            },
                            timeout=90,
                        )
                    created += 1
                    if response.status_code in (400, 401, 403, 413, 415, 429):
                        entries[state_key]["status"] = "failed"
                        atomic_json(args.state, state)
                    result = http_json(response)
                    operation = result["path"]
                    if not re.fullmatch(r"operations/[A-Za-z0-9_-]+", operation):
                        raise ValueError("Invalid operation path")
                    record = {"operation": operation, "file": name, "status": "pending"}
                    entries[state_key] = record
                    atomic_json(args.state, state)
                try:
                    asset_id = poll(session, record["operation"])
                except RuntimeError as exc:
                    if str(exc).startswith("Upload operation failed:"):
                        record["status"] = "failed"
                        atomic_json(args.state, state)
                    raise
                record["assetId"] = asset_id
                record["status"] = "complete"
                atomic_json(args.state, state)
            except (requests.RequestException, ValueError, RuntimeError, TimeoutError, KeyError) as exc:
                print(f"{name}: {exc}", file=sys.stderr)
                failures += 1
                # An account moderation or permission error must not trigger another upload.
                if "HTTP 403" in str(exc) or "HTTP 401" in str(exc) or "User is moderated" in str(exc):
                    print("Upload permission denied. Resolve the account/asset restriction before resuming.", file=sys.stderr)
                    break
                # Stop on uncertain submissions and quota/auth errors; preserve checkpoint.
                if entries.get(state_key, {}).get("status") in {"submitting", "failed"}:
                    break
                continue
        for logical in keys:
            ids[logical] = asset_id
        atomic_json(args.ids, ids)
        print(f"{name} -> {asset_id}")
    count = sum(k in ids for k in mapping)
    print(f"{count}/{len(mapping)} logical asset paths mapped; {created} new requests; {failures} failures.")
    return 1 if failures or problems else 0


if __name__ == "__main__":
    sys.exit(main())
