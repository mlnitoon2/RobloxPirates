"""Build a Roblox-compatible glyph atlas locally from the authorized original APK."""
import argparse, io, json, math, zipfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

def read_font(path):
    with zipfile.ZipFile(path) as archive:
        for name in archive.namelist():
            if name.lower().endswith("/font/blue_highway.ttf"):
                return archive.read(name)
        for name in archive.namelist():
            if name.lower().endswith(".apk"):
                with zipfile.ZipFile(io.BytesIO(archive.read(name))) as apk:
                    return apk.read("assets/font/blue_highway.ttf")
    raise ValueError("The archive does not contain assets/font/blue_highway.ttf")

def luau(value):
    if isinstance(value,dict):
        return "{"+",".join("["+json.dumps(str(k))+"]="+luau(v) for k,v in value.items())+"}"
    if isinstance(value,str): return json.dumps(value)
    return str(value)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk", nargs="?", type=Path)
    a=p.parse_args()
    root=Path(__file__).resolve().parents[1]
    candidates=[a.apk] if a.apk else sorted(Path.home().joinpath("Downloads").glob("android-comsixwavesraftpirates*.zip"),key=lambda p:p.stat().st_mtime,reverse=True)
    if not candidates: p.error("Pass the path to your original APK or APK ZIP.")
    data=read_font(candidates[0])
    # The native blue_highway.bin uses 16 pixels.
    font=ImageFont.truetype(io.BytesIO(data),16)
    ascent,descent=font.getmetrics()
    height=ascent+descent
    image=Image.new("RGBA",(512,512))
    draw=ImageDraw.Draw(image)
    glyphs={}
    x,y=1,1
    for cp in list(range(33,127))+list(range(160,256))+[0x2013,0x2014,0x2018,0x2019,0x201c,0x201d,0x2022,0x2026]:
        char=chr(cp)
        box=font.getbbox(char)
        advance=max(1,math.ceil(font.getlength(char)))
        width=max(advance,box[2],1)
        if x+width+1>512:
            x=1
            y+=height+2
        if y+height+1>512: raise RuntimeError("Atlas exceeds bounds")
        draw.text((x,y),char,font=font,fill=(255,255,255,255))
        glyphs[str(cp)]={"x":x,"y":y,"w":width,"advance":advance}
        x+=width+2
    logical="gfx/font/blue_highway.png"
    stage="gfx/font/blue_highway.png"
    manifest=root/"src/upload-files.json"
    mapping=json.loads(manifest.read_text(encoding="utf-8"))
    staging=root/"staging"/stage
    staging.parent.mkdir(parents=True,exist_ok=True)
    image.save(staging)
    mapping[logical]=stage
    manifest.write_text(json.dumps(mapping,indent=2)+"\n",encoding="utf-8")
    (root/"src/upload-original-font.json").write_text(json.dumps({logical:stage},indent=2)+"\n",encoding="utf-8")
    meta={"blue_highway":{"image":logical,"height":height,"space":math.ceil(font.getlength(" ")),"spacing":0,"glyphs":glyphs}}
    (root/"src/Generated/BlueHighway.luau").write_text("return "+luau(meta)+"\n",encoding="utf-8")
    print("Original glyph atlas generated. Upload only src/upload-original-font.json, then regenerate AssetIds.")

if __name__=="__main__":
    main()
