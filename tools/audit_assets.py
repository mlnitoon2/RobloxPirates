"""Offline readiness audit for authorized converted media. No uploads or network."""
import argparse
import json
from pathlib import Path

def valid_id(value):
    if isinstance(value, bool):
        return False
    value = str(value).removeprefix("rbxassetid://")
    return value.isascii() and value.isdecimal() and int(value) > 0

def audit(mapping, ids, stage):
    missing_ids, missing_files, invalid = [], [], []
    for logical, relative in sorted(mapping.items()):
        value = ids.get(logical, ids.get(relative))
        if value is None:
            missing_ids.append(logical)
        elif not valid_id(value):
            invalid.append(logical)
        candidate = (stage / relative).resolve()
        if not candidate.is_relative_to(stage.resolve()) or not candidate.is_file():
            missing_files.append(logical)
    return {
        "logical_resources": len(mapping),
        "unique_files": len(set(mapping.values())),
        "mapped": len(mapping) - len(missing_ids) - len(invalid),
        "missing_ids": missing_ids,
        "invalid_ids": invalid,
        "missing_files": missing_files,
    }

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--manifest", type=Path, default=Path("src/upload-files.json"))
    p.add_argument("--ids", type=Path, default=Path("ids.json"))
    p.add_argument("--stage", type=Path, default=Path("staging"))
    p.add_argument("--report", type=Path)
    p.add_argument("--require-complete", action="store_true")
    a = p.parse_args()
    if not a.manifest.is_file():
        p.error("Complete resource pack manifest missing; follow SETUP.md section 2.")
    mapping = json.loads(a.manifest.read_text(encoding="utf-8"))
    ids = json.loads(a.ids.read_text(encoding="utf-8")) if a.ids.is_file() else {}
    if not isinstance(mapping, dict) or not mapping or not isinstance(ids, dict):
        p.error("Expected nonempty manifest and JSON ID map")
    result = audit(mapping, ids, a.stage)
    summary = json.dumps(result, indent=2)
    if a.report:
        a.report.write_text(summary + "\n", encoding="utf-8")
    print(f'{result["mapped"]}/{result["logical_resources"]} logical resource IDs mapped; '
          f'{len(result["missing_files"])} missing staged resource paths; '
          f'{len(result["invalid_ids"])} invalid IDs.')
    print("Offline ID audit only; Roblox permissions, moderation and playback require Studio.")
    if a.require_complete and (result["missing_ids"] or result["invalid_ids"] or result["missing_files"]):
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
