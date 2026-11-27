"""Normalize service bindings and top-level spacing; verify separately from StyLua."""
import argparse
import re
from pathlib import Path

SERVICE = re.compile(r'\blocal\s+(\w+)\s*=\s*game:GetService\("([^"]+)"\)')
TOKEN = re.compile(r'--\[\[.*?\]\]|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|\b[A-Za-z_]\w*\b', re.S)

def normalize(source):
    names = {match[1]: match[2] for match in SERVICE.finditer(source) if match[1] != match[2]}
    if re.search(r'\blocal W = require\(.*Widgets\)', source):
        names["W"] = "Widgets"
    source = TOKEN.sub(lambda match: names.get(match[0], match[0]), source)
    source = re.sub(r'([^\n])\n(?=(?:local )?function [A-Za-z_])', r'\1\n\n', source)
    source = re.sub(r'(game:GetService\("[^"]+"\)\n)(?=local \w+\s*=\s*require)', r'\1\n', source)
    return source

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fix", action="store_true")
    args = parser.parse_args()
    paths = set()
    for root in ("src/Hydra", "src/Pirates", "src/Server", "vendor/Hydra"):
        paths.update(Path(root).rglob("*.luau"))
    paths.update(p for p in (Path("demo.client.luau"), Path("src/server.server.luau"), Path("src/client.client.luau")) if p.exists())
    errors = []
    for path in sorted(paths):
        source = path.read_text(encoding="utf-8")
        updated = normalize(source)
        if args.fix and source != updated:
            path.write_text(updated, encoding="utf-8")
        elif not args.fix:
            for match in SERVICE.finditer(source):
                if match[1] != match[2]:
                    errors.append(f"{path}: use {match[2]}, not {match[1]}")
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"Checked {len(paths)} authored Luau files")

if __name__ == "__main__":
    main()
