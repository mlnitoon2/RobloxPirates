"""Import ONLY the eight static JSON tables, never player databases or server secrets."""
import argparse
import json
from pathlib import Path
import zipfile

TABLES = ("grid_objects", "store_items", "quests", "zones", "discoveries",
          "map_collision", "blueprints", "materials")

def lua(value):
    if isinstance(value, dict):
        return "{" + ",".join("[" + lua(key) + "]=" + lua(item) for key, item in value.items()) + "}"
    if isinstance(value, list):
        return "{" + ",".join(map(lua, value)) + "}"
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return str(value).lower()
    return str(value)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--output", type=Path, default=Path("src/StaticData"))
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(args.archive) as archive:
        for name in TABLES:
            matches = [p for p in archive.namelist() if p.endswith("/data/static/" + name + ".json")]
            if len(matches) != 1:
                raise ValueError(f"Expected one static table {name}, found {len(matches)}")
            data = json.loads(archive.read(matches[0]))
            (args.output / (name + ".luau")).write_text("return " + lua(data) + "\n", encoding="utf-8")
            print(name, len(data))
    (args.output / "init.luau").write_text(
        "return {\n" + "".join(f"    {name} = require(script.{name}),\n" for name in TABLES) + "}\n",
        encoding="utf-8")

if __name__ == "__main__":
    main()
