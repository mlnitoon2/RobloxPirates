"""Update only authored client and engine code. Keep all local assets and configuration."""
from pathlib import Path
from urllib.request import Request,urlopen
from datetime import datetime
import argparse,hashlib,json,shutil,sys

ROOT=Path(__file__).resolve().parents[1]
REPO="mlnitoon2/RobloxPirates"
FILES="""vendor/Hydra/Canvas.luau
vendor/Hydra/TileMap.luau
vendor/Hydra/AEAnim.luau
vendor/Hydra/MenuRedux.luau
vendor/Hydra/BitmapFont.luau
vendor/Hydra/SoundEngine.luau
vendor/Hydra/Resources.luau
src/Pirates/ProfileClient.luau
src/Pirates/TitleView.luau
src/Pirates/Raft.luau
src/Pirates/AdminView.luau
src/Pirates/DaringView.luau
src/Server/Rules.luau
src/Server/RequestService.luau
src/Server/PlayerDataService.luau
src/StaticData/grid_objects.luau
src/StaticData/blueprints.luau
src/StaticData/store_items.luau
src/StaticData/quests.luau
data/quests.json
tools/fix_dive_texture.py
tools/dive-clean-upload.json
src/Pirates/GameClient.luau
src/Server/BattleService.luau
src/Server/BattleRules.luau
src/Server/LiveBattleService.luau
src/Server/WorldDirectory.luau
src/Pirates/BattleLobby.luau
src/Pirates/BattleView.luau
src/Pirates/BattleModeState.luau
src/Pirates/BattlePlacementView.luau
src/Pirates/BattleRafts.luau
src/Pirates/BattleMenus.luau
src/Pirates/DiceSlider.luau
src/Pirates/RaftRenderer.luau
src/Pirates/FleetView.luau
src/Pirates/DiveView.luau
src/Pirates/DivingGame.luau
src/Pirates/ClientController.luau
src/Pirates/Hud.luau
src/Pirates/PanelView.luau
src/Pirates/NativeGeometry.luau
src/Pirates/StoreView.luau
src/Pirates/OriginalMenu.luau
src/Pirates/QuestView.luau
src/Pirates/MapView.luau
src/Pirates/PlacementPreview.luau
src/Pirates/DefaultData.luau
src/Pirates/ObjectSelectionView.luau
src/Pirates/SettingsView.luau
src/Generated/init.luau
tools/prepare_original_font.py""".splitlines()

def get(url):
    with urlopen(Request(url,headers={"User-Agent":"RaftPiratesLocalUpdater"}),timeout=60) as r:
        return r.read()

def main():
    if not (ROOT/"default.project.json").is_file(): sys.exit("Run in your existing RobloxPirates directory.")
    try:
        head=json.loads(get(f"https://api.github.com/repos/{REPO}/commits/main"))
        revision=head["sha"]
        tree=json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/{head['commit']['tree']['sha']}?recursive=1"))
        hashes={x["path"]:x["sha"] for x in tree["tree"]}
        payload={}
        for path in FILES:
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
