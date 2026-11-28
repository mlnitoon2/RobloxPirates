"""Convert the checked-in native assets to lazy Luau resources, without executing scripts."""
import argparse
import base64
import gzip
import zlib
import collections
import json
import math
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path


def lua(value):
    if isinstance(value, dict):
        return "{" + ",".join("[" + lua(k) + "]=" + lua(v) for k, v in value.items()) + "}"
    if isinstance(value, (list, tuple)):
        return "{" + ",".join(map(lua, value)) + "}"
    if isinstance(value, str):
        return '"' + "".join("\\" + c if c in '\\"' else "\\%03d" % ord(c) if ord(c) < 32 else c for c in value) + '"'
    if isinstance(value, bool):
        return str(value).lower()
    if isinstance(value, float) and not math.isfinite(value):
        raise ValueError("nonfinite resource value")
    return str(value)


def parse_xml(data):
    try:
        return ET.fromstring(data)
    except ET.ParseError:
        s = data.decode("utf-16" if data.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig")
        s = re.sub(r"<\?xml[^?]*\?>", "", s, count=1)
        s = re.sub(r"<!\[CDATA\[.*?\]\]>|<!--.*?-->", lambda m: m[0] if m[0].startswith("<![CDATA[") else "", s, flags=re.S)

        def protect(m):
            content = m[2]
            if "<![CDATA[" in content:
                return m[0]
            content = re.sub(r"&(?!amp;|lt;|gt;|quot;|apos;|#\d+;|#x[0-9a-fA-F]+;)", "&amp;", content)
            return m[1] + content.replace("<", "&lt;").replace(">", "&gt;") + m[3]

        return ET.fromstring(re.sub(r"(<(?:event|function)\b[^>]*>)(.*?)(</(?:event|function)>)", protect, s, flags=re.S))


def xml_node(element):
    result = dict(tag=element.tag, attrs=dict(element.attrib), children=[xml_node(child) for child in element])
    if element.text and element.text.strip():
        result["text"] = element.text.strip()
    props = {}
    for event in element.findall("event"):
        if event.get("name") != "onInit":
            continue
        for match in re.finditer(r'component(?::GetVar)?\(\s*"([^"]+)"\s*\)\s*:\s*Set(?:String|Float|Int)?\(\s*("(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?)\s*\)', event.text or ""):
            key, value = match.groups()
            try:
                props[key] = json.loads(value) if value.startswith('"') else float(value) if "." in value else int(value)
            except ValueError:
                pass
    if props:
        result["props"] = props
    return result


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def take(self, size):
        if size < 0 or self.pos + size > len(self.data):
            raise ValueError("truncated animation")
        result = self.data[self.pos:self.pos + size]
        self.pos += size
        return result

    def uint(self):
        return struct.unpack("<I", self.take(4))[0]

    def count(self):
        value = self.uint()
        if value > 100000 or value > len(self.data) - self.pos:
            raise ValueError("invalid animation count")
        return value

    def align(self):
        self.take((-self.pos) % 4)

    def string(self):
        value = self.take(self.uint())
        if not value or value[-1] != 0:
            raise ValueError("invalid animation string")
        self.align()
        return value[:-1].decode("utf-8")

    def array(self, size):
        values = [self.take(size) for _ in range(self.count())]
        self.align()
        return values


def animation(data, archive):
    reader = Reader(data)
    images, comps = [], []
    for _ in range(reader.count()):
        images.append(reader.string())
        reader.take(8)
    reader.align()
    for composition_index in range(reader.count()):
        name = reader.string()
        comp_header = reader.take(12)
        width, height, marker = struct.unpack_from("<hhf", comp_header)
        layers, duration = [], 0
        for _ in range(reader.count()):
            layer_name, parent = reader.string(), reader.string()
            header = reader.take(16)
            order, kind, image = [struct.unpack_from("<h", header, offset)[0] for offset in (0, 4, 8)]
            keys = {key: [] for key in ("crop", "anchor", "position", "scale", "rotation", "opacity", "sprite")}
            times = []
            for _ in range(reader.count()):
                t = struct.unpack("<f", reader.take(4))[0]
                if not math.isfinite(t):
                    raise ValueError("invalid animation time")
                times.append(t)
                duration = max(duration, t)
                for i, size in enumerate((20, 12, 12, 12, 8, 8, 12, 8)):
                    values = reader.array(size)
                    if i < 6 and values and values[0][0] != 255:
                        floats = struct.unpack_from("<" + "f" * ((size - 4) // 4), values[0], 4)
                        keys[list(keys)[i]].append([t, values[0][0], *floats])

                def fonts():
                    for _ in range(reader.count()):
                        reader.take(16)
                        reader.string()
                        reader.take(8)

                if not archive:
                    fonts()
                reader.array(8)
                if archive:
                    fonts()
                for j in range(reader.count()):
                    flags, value = reader.take(4), reader.string()
                    if j == 0 and flags[0] != 255:
                        keys["sprite"].append([t, flags[0], value])
            reader.align()
            for values in keys.values():
                values.sort(key=lambda row: row[0])
            path = images[image] if kind != 2 and 0 <= image < len(images) else ""
            if path.endswith(".xml") and "/" not in path:
                path = "xml_resources/" + path
            layers.append(dict(name=layer_name, parent=parent, order=order, type=kind, imageIndex=image, path=path, start=min(times, default=0), endTime=max(times, default=0), keys={k: v for k, v in keys.items() if v}))
        comps.append(dict(name=name, index=composition_index, width=width, height=height, marker=marker, flag=bool(comp_header[8]), duration=duration, layers=layers))
    if reader.pos != len(data):
        raise ValueError("trailing animation bytes")
    for comp in comps:
        for layer in comp["layers"]:
            if layer["type"] == 2 and 0 <= layer["imageIndex"] < len(comps):
                layer["child"] = comps[layer["imageIndex"]]["name"]
    return {comp["name"]: comp for comp in comps}


def decode_animation(data):
    for archive in (False, True):
        try:
            return animation(data, archive)
        except (ValueError, UnicodeError, struct.error) as exc:
            last = exc
    raise ValueError(str(last))


def particle(data):
    if len(data) < 128:
        raise ValueError("short PSI")
    f = lambda offset: struct.unpack_from("<f", data, offset)[0]
    pair = lambda offset: [f(offset), f(offset + 4)]
    result = dict(emission=struct.unpack_from("<I", data, 4)[0], lifetime=f(8), particleLife=pair(12), direction=f(20), spread=f(24), relative=bool(data[28]), speed=pair(32), gravity=pair(40), radial=pair(48), tangential=pair(56), sizeStart=f(64), sizeEnd=f(68), sizeVariation=f(72), spinStart=f(76), spinEnd=f(80), spinVariation=f(84), colorStart=[f(i) for i in range(88, 104, 4)], colorEnd=[f(i) for i in range(104, 120, 4)], colorVariation=f(120), alphaVariation=f(124))
    reader = Reader(data)
    reader.pos = 128
    while reader.pos < len(data):
        tag = reader.take(1)[0]
        if tag == 0:
            result["editorFlag"] = reader.take(1)[0]
        elif tag == 1:
            result["editorPosition"] = list(struct.unpack("<ff", reader.take(8)))
        elif tag == 2:
            length = reader.uint()
            if length > len(data) - reader.pos and data[reader.pos:] == bytes([3,0,0,0,0,4,0,0,0,0,5,0,0,0,0,0,0,0,0]):
                result["omittedEditorPath"] = True
                continue
            path = reader.take(length).decode("utf-8").replace("\\", "/")
            result["textureName"] = path.rsplit("/", 1)[-1]
        elif tag in (3, 4):
            result["shapePoints" if tag == 3 else "pathPoints"] = [list(struct.unpack("<ff", reader.take(8))) for _ in range(reader.count())]
        elif tag == 5:
            result["pathDuration"], result["pathMode"] = struct.unpack("<fI", reader.take(8))
        else:
            raise ValueError("unknown PSI metadata tag")
    return result


def tilemap(data):
    root=ET.fromstring(data)
    w,h,tw,th=(int(root.attrib[k]) for k in ("width","height","tilewidth","tileheight"))
    if root.attrib["orientation"]!="orthogonal":
        raise ValueError("unsupported map orientation")
    ts=root.find("tileset")
    image=ts.find("image")
    layers=[]
    for layer in root.findall("layer"):
        d=layer.find("data")
        if d.attrib["encoding"]!="base64":
            raise ValueError("unsupported map encoding")
        raw=base64.b64decode(d.text)
        compression=d.get("compression")
        if compression=="zlib":
            raw=zlib.decompress(raw)
        elif compression=="gzip":
            raw=gzip.decompress(raw)
        elif compression:
            raise ValueError("unsupported map compression")
        gids=list(struct.unpack("<"+"I"*(len(raw)//4),raw))
        if len(gids)!=w*h:
            raise ValueError("incorrect tile count")
        layers.append(dict(name=layer.attrib["name"],gids=gids))
    return dict(width=w,height=h,tileWidth=tw,tileHeight=th,image=image.attrib["source"],imageWidth=int(image.attrib["width"]),imageHeight=int(image.attrib["height"]),firstGid=int(ts.attrib["firstgid"]),layers=layers)


def write_section(output, name, values):
    folder = output / (name + "Data")
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("Entry_*.luau"):
        old.unlink()
    index = {}
    count = 0
    for key, value in sorted(values.items()):
        if name == "animations":
            index[key] = {}
            for subkey, comp in sorted(value.items()):
                entry = "Entry_" + str(count)
                count += 1
                index[key][subkey] = entry
                (folder / (entry + ".luau")).write_text("return " + lua(comp) + "\n", encoding="utf-8")
        else:
            entry = "Entry_" + str(count)
            count += 1
            index[key] = entry
            (folder / (entry + ".luau")).write_text("return " + lua(value) + "\n", encoding="utf-8")
    body = """local function load(entries)
    return setmetatable({}, {__index=function(t,k)
        local name=entries[k]
        if not name then return nil end
        local value=require(folder[name])
        rawset(t,k,value)
        return value
    end})
end
"""
    prefix = "local folder=script.Parent." + folder.name + "\nlocal index=" + lua(index) + "\n"
    if name == "animations":
        body += """return setmetatable({}, {__index=function(t,path)
    local entries=index[path]
    if not entries then return nil end
    local group={}
    for name,module in entries do group[name]=require(folder[module]) end
    rawset(t,path,group)
    return group
end})
"""
    else:
        body += "return load(index)\n"
    (output / (name + ".luau")).write_text(prefix + body, encoding="utf-8")


def convert(assets, output):
    sections = {name: {} for name in ("menus", "templates", "atlases", "images", "animations", "particles", "nineSlices", "maps")}
    warnings, counts = [], collections.Counter()
    for path in sorted(assets.rglob("*")):
        if not path.is_file() or "@2x" in path.name:
            continue
        key = path.relative_to(assets).as_posix()
        try:
            if path.suffix == ".xml":
                root = parse_xml(path.read_bytes())
                if root.tag in ("menu", "template", "NineSlice"):
                    section = {"menu": "menus", "template": "templates", "NineSlice": "nineSlices"}[root.tag]
                    sections[section][path.stem if root.tag == "template" else key] = xml_node(root)
                elif root.tag == "TextureAtlas":
                    image = root.attrib["imagePath"]
                    sections["images"][image] = dict(w=int(root.get("width", 0)), h=int(root.get("height", 0)))
                    cells = {}
                    for child in root.findall("sprite"):
                        a = child.attrib
                        if a.get("r") == "y":
                            counts["rotated_cells_require_pack"] += 1
                            continue
                        x, y, w, h = [int(a[k]) for k in ("x", "y", "w", "h")]
                        cells[a["n"]] = dict(x=x, y=y, w=w, h=h, ox=int(a.get("oX", 0)), oy=int(a.get("oY", 0)), ow=int(a.get("oW", w)), oh=int(a.get("oH", h)))
                    sections["atlases"][key] = dict(image=image, cells=cells)
                    counts["atlas_cells"] += len(cells)
            elif path.suffix.lower() == ".png":
                header = path.read_bytes()[:24]
                if header.startswith(b"\x89PNG\r\n\x1a\n"):
                    w, h = struct.unpack_from(">II", header, 16)
                    sections["images"].setdefault(key, dict(w=w, h=h))
            elif path.suffix.lower() == ".pvr":
                header = path.read_bytes()[:52]
                if len(header) == 52 and header[44:48] == b"PVR!":
                    h, w = struct.unpack_from("<II", header, 4)
                    sections["images"].setdefault(key, dict(w=w, h=h))
            elif path.suffix == ".tmx":
                sections["maps"][path.stem]=tilemap(path.read_bytes())
            elif path.suffix == ".psi":
                sections["particles"][key] = particle(path.read_bytes())
            elif path.suffix == ".bin" and key.startswith("xml_bin/"):
                sections["animations"][key] = decode_animation(path.read_bytes())
        except (ValueError, KeyError, UnicodeError, struct.error, ET.ParseError) as exc:
            warnings.append(key + ": " + str(exc))
    output.mkdir(parents=True, exist_ok=True)
    for name, values in sections.items():
        write_section(output, name, values)
        counts[name] = len(values)
    counts["map_layers"]=sum(len(m["layers"]) for m in sections["maps"].values())
    counts["compositions"] = sum(map(len, sections["animations"].values()))
    (output / "init.luau").write_text("return {" + ",".join(name + "=require(script." + name + ")" for name in sections) + "}\n", encoding="utf-8")
    report = {"counts": dict(counts), "warnings": warnings}
    (output.parent / "native-resource-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    if not sections["menus"] or not sections["animations"] or len(sections["particles"]) != 23:
        raise RuntimeError("incomplete native resource import")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("assets", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    convert(args.assets, args.output)
