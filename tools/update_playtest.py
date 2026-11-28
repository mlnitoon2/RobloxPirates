"""Update only authored client and engine code. Keep all local assets and configuration."""
from pathlib import Path
from urllib.request import Request,urlopen
from datetime import datetime
import argparse,hashlib,json,shutil,sys

ROOT=Path(__file__).resolve().parents[1]
REPO="mlnitoon2/RobloxPirates"
# Discover authored modules from the pinned revision rather than maintaining a
# partial list that can miss a new server module. Never sync generated media,
# asset mappings, the Studio place, project settings or PlayerState libraries.
CODE_PREFIXES = ("src/Pirates/", "src/Server/", "src/StaticData/", "vendor/Hydra/")
EXTRA_FILES = {
    "src/client.client.luau", "src/server.server.luau",
    "src/Generated/init.luau", "src/Generated/ResourceOverlay.luau",
    "data/quests.json", "tools/fix_dive_texture.py",
    "tools/dive-clean-upload.json", "tools/prepare_original_font.py",
}

def update_paths(hashes):
    return sorted(path for path in hashes if path in EXTRA_FILES or
                  (path.endswith(".luau") and path.startswith(CODE_PREFIXES)))

def get(url):
    with urlopen(Request(url,headers={"User-Agent":"RaftPiratesLocalUpdater"}),timeout=60) as r:
        return r.read()

def main():
    if not (ROOT/"default.project.json").is_file(): sys.exit("Run in your existing RobloxPirates directory.")
    try:
        head=json.loads(get(f"https://api.github.com/repos/{REPO}/commits/main"))
        revision=head["sha"]
        tree=json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/{head['commit']['tree']['sha']}?recursive=1"))
        if tree.get("truncated"): raise ValueError("Incomplete repository tree")
        hashes={x["path"]:x["sha"] for x in tree["tree"] if x["type"]=="blob"}
        payload={}
        for path in update_paths(hashes):
            if path == "src/Pirates/DevProducts.luau" and (ROOT/path).is_file():
                print("Preserved local developer product configuration",path)
                continue
            data=get(f"https://raw.githubusercontent.com/{REPO}/{revision}/{path}")
            actual=hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
            if actual!=hashes[path]: raise ValueError("Integrity check failed: "+path)
            payload[path]=data
            print("Verified",path)
    except Exception as e:
        sys.exit(f"Download failed, no files changed: {e}")
    backup=ROOT/("playtest-backup-"+datetime.now().strftime("%Y%m%d-%H%M%S-%f"))
    for path,data in payload.items():
        p=ROOT/path
        if p.exists():
            dest=backup/path
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(p,dest)
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(data)
    print(f"Updated {len(payload)} files to {revision[:12]}; backups: {backup.name}")
    print("AssetIds, all converted media and PlayerState configuration preserved.")

if __name__=="__main__":
    main()
