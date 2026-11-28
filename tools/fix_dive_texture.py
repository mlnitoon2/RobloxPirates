"""Clean premultiplied alpha on the six original diving scroll-band cells.
Does not modify the uploaded image or other atlas cells. Requires Pillow.
Use --apply only after previewing; a backup is created. Reupload the changed
atlas to Roblox to use the cleaned pixels (existing asset IDs are immutable).
"""
import argparse
from pathlib import Path
from PIL import Image
import shutil

CELLS=((260,259,46,128),(213,259,46,128),(204,130,198,128),(1,379,198,128),(204,1,198,128),(1,250,198,128))

def repair(image):
    image=image.convert("RGBA")
    if image.size!=(512,512):
        raise ValueError("Expected original 512x512 rp_diving atlas")
    for x,y,w,h in CELLS:
        # Un-premultiply partial-alpha RGB while preserving opacity and all
        # fully opaque pixels. This is limited to the original scrolling bands.
        for yy in range(y,y+h):
            for xx in range(x,x+w):
                r,g,b,a=image.getpixel((xx,yy))
                if 0<a<255:
                    image.putpixel((xx,yy),(min(255,round(r*255/a)),min(255,round(g*255/a)),min(255,round(b*255/a)),a))
    return image

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("atlas",type=Path,nargs="?",default=Path("staging/gfx/menu/rp_diving.png"))
    parser.add_argument("--apply",action="store_true")
    args=parser.parse_args()
    src=args.atlas
    out=src.with_name(src.stem+"_clean.png")
    if args.apply:
        backup=src.with_name(src.stem+"_original.png")
        if backup.exists(): raise SystemExit("Backup exists; refusing to un-premultiply twice")
        shutil.copy2(src,backup)
        out=src
    with Image.open(src) as image:
        result=repair(image)
    result.save(out)
    print("Cleaned",out)

if __name__=="__main__":
    main()
