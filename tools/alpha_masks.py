"""Generate packed alpha masks from the converted original PNG textures."""
import argparse
import json
from pathlib import Path
from PIL import Image


def generate(manifest, staging, output):
    mapping = json.loads(manifest.read_text(encoding="utf-8"))
    masks = output / "AlphaMasksData"
    masks.mkdir(parents=True, exist_ok=True)
    entries, by_file = {}, {}
    for resource, relative in sorted(mapping.items()):
        path = staging / relative
        if path.suffix.lower() != ".png" or not path.is_file():
            continue
        if relative in by_file:
            entries[resource] = by_file[relative]
            continue
        with Image.open(path) as image:
            alpha = image.convert("RGBA").getchannel("A")
            width, height = alpha.size
            pixels = alpha.tobytes()
        stride = (width + 7) // 8
        rows = []
        for y in range(height):
            row = bytearray(stride)
            for x, value in enumerate(pixels[y * width:(y + 1) * width]):
                if value:
                    row[x // 8] |= 1 << (x % 8)
            rows.append(json.dumps(row.hex()))
        name = f"Entry_{len(by_file)}"
        (masks / (name + ".luau")).write_text(
            f"return {{width={width},height={height},rows={{" + ",".join(rows) + "}}\n",
            encoding="utf-8",
        )
        by_file[relative] = name
        entries[resource] = name
    index = "{" + ",".join("[" + json.dumps(k) + "]=" + json.dumps(v) for k,v in entries.items()) + "}"
    (output / "alphaMasks.luau").write_text(
        "local folder=script.Parent.AlphaMasksData\nlocal index=" + index
        + "\nlocal cache={}\nreturn setmetatable({}, {__index=function(_,key) local name=index[key] if not name then return nil end if not cache[name] then cache[name]=require(folder[name]) end return cache[name] end})\n",
        encoding="utf-8",
    )
    print(f"{len(by_file)} unique masks, {len(entries)} resource keys")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", type=Path)
    parser.add_argument("staging", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    generate(args.manifest, args.staging, args.output)
