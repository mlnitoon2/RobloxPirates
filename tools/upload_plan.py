"""Make a deduplicated asset-upload CSV from converter upload-files.json.
Fill the ID column after authorized uploads in Studio/Creator Dashboard.
Run again with --apply to create ids.json for tools/asset_ids.py.
"""
import argparse,csv,json
from pathlib import Path
def main():
    p=argparse.ArgumentParser()
    p.add_argument("manifest",type=Path)
    p.add_argument("csv",type=Path)
    p.add_argument("--apply",type=Path)
    a=p.parse_args()
    mapping=json.loads(a.manifest.read_text(encoding="utf-8"))
    unique=sorted(set(mapping.values()))
    if a.apply:
        with a.csv.open(encoding="utf-8-sig",newline="") as f:
            ids={row["file"]:row["asset_id"].strip() for row in csv.DictReader(f) if row["asset_id"].strip()}
        if any(not v.isdecimal() or int(v)<=0 for v in ids.values()):p.error("IDs must be positive integers")
        a.apply.write_text(json.dumps({key:ids[file] for key,file in mapping.items() if file in ids},indent=2),encoding="utf-8")
        print(f"{len(ids)}/{len(unique)} unique uploads mapped")
    else:
        with a.csv.open("w",encoding="utf-8",newline="") as f:
            w=csv.writer(f);w.writerow(["file","asset_id"]);w.writerows((name,"") for name in unique)
        print(f"{len(unique)} unique upload files for {len(mapping)} resource paths")
if __name__=="__main__":main()
