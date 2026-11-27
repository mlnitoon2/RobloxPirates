"""Turn a JSON mapping of uploaded asset IDs into a Luau AssetIds module."""
import argparse,json
from pathlib import Path
def main():
    p=argparse.ArgumentParser()
    p.add_argument("ids",type=Path)
    p.add_argument("--upload-files",type=Path)
    p.add_argument("--output",type=Path,default=Path(__file__).resolve().parent.parent/"src"/"AssetIds.luau")
    a=p.parse_args()
    ids=json.loads(a.ids.read_text(encoding="utf-8"))
    if not isinstance(ids,dict): p.error("Expected a JSON object mapping paths to IDs")
    if a.upload_files:
        for logical,staged in json.loads(a.upload_files.read_text(encoding="utf-8")).items():
            if staged in ids and logical not in ids: ids[logical]=ids[staged]
    lines=["return {"]
    for key,value in sorted(ids.items()):
        value=str(value).removeprefix("rbxassetid://")
        if not value.isdecimal() or int(value)<=0: p.error("Invalid Roblox asset ID for "+key)
        lines.append("    ["+json.dumps(key,ensure_ascii=False)+"] = "+json.dumps(value)+",")
    lines.append("}")
    a.output.write_text("\n".join(lines)+"\n",encoding="utf-8")
if __name__=="__main__": main()
