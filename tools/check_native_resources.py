"""Validate the committed native import without requiring Roblox Studio."""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "src" / "Generated"
native = root / "NativeResources"
report = json.loads((root / "native-resource-report.json").read_text(encoding="utf-8"))
counts = report["counts"]
expected = {
    "menus": 55,
    "templates": 46,
    "atlases": 62,
    "images": 84,
    "compositions": 169,
    "particles": 23,
    "nineSlices": 2,
    "maps": 5,
}
for name, minimum in expected.items():
    assert counts[name] >= minimum, (name, counts[name], minimum)
sections = ("menus", "templates", "atlases", "images", "animations", "particles", "nineSlices", "maps")
for name in sections:
    index = (native / (name + ".luau")).read_text(encoding="utf-8")
    entries = set(re.findall(r'"(Entry_\d+)"', index))
    actual = {path.stem for path in (native / (name + "Data")).glob("Entry_*.luau")}
    assert entries == actual, (name, entries - actual, actual - entries)
    expected_count = counts["compositions"] if name == "animations" else counts[name]
    assert len(actual) == expected_count, (name, len(actual), expected_count)
    for entry in actual:
        content = (native / (name + "Data") / (entry + ".luau")).read_text(encoding="utf-8")
        assert content.startswith("return {") and content.rstrip().endswith("}"), (name, entry)
# Verify original serialized composition IDs when the regenerated import includes them.
animation_index = (native / "animations.luau").read_text(encoding="utf-8")
indexed = 0
for group in re.findall(r'\["[^"\n]+\.bin"\]=\{([^{}]+)\}', animation_index):
    modules = re.findall(r'"(Entry_\d+)"', group)
    ids = []
    for module in modules:
        content = (native / "animationsData" / (module + ".luau")).read_text(encoding="utf-8")
        match = re.search(r'\["index"\]=(\d+)', content)
        if match:
            ids.append(int(match.group(1)))
    if ids:
        assert len(ids) == len(modules) and sorted(ids) == list(range(len(modules))), (modules, ids)
        indexed += len(ids)
print(f"Native resource manifest and all generated module references verified ({indexed} indexed compositions).")
