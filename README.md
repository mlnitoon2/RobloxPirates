# RobloxPirates

![Estimated client progress](https://img.shields.io/badge/Client_port-39%25-orange)

**Estimated client port progress: 39%.** See [scope and calculation](PROGRESS.md). This excludes the server and is not a verified parity score.

Client-only Roblox reconstruction of Raft Pirates, built with HydraLuau. This is an interactive offline preview, not a finished game.

## Setup and asset installation

Follow [SETUP.md](SETUP.md) for the complete Windows/Rojo walkthrough, APK conversion, automatic Open Cloud uploader, SmartBlox installation, and publishing instructions.

## Run in Studio

Clone this repository, install Rojo 7 and the Rojo Studio plugin, then run:

```powershell
rojo serve
```

Connect the plugin and press Play. HydraLuau is vendored at a recorded commit so a second checkout is not required to run the preview. To update the engine after cloning HydraLuau next to this repo:

```powershell
.\tools\sync-hydra.ps1
```

## Current client

- 640x400 resolution-independent 2D canvas.
- SparseGrid and 6x6 Raft component placement, removal, overlap checks and battle-point totals based on the C++ reconstruction.
- Isometric ocean projection, pan and zoom.
- Diving gameplay based on the reconstructed 20-second game, including gear/mine spawning, speed increases, collision, controls and local results.
- Original atlas metadata for seven sheets and 6 menus / 4 templates; missing image IDs fall back to clearly identified debug graphics in the preview.
- Generic Menu Redux and AE playback supplied by HydraLuau, including the actual extracted diving robot tracks. Optional raft artwork rendering, parallax diving layers, sound hooks, and offline inventory/map/shop inspection panels.

The three build objects and prices/statistics are preview fixtures, not recovered server data. Original server-backed transactions, world state, tutorial, combat, progression, full dynamic menu events and multiplayer are not implemented. Shop and inventory are offline previews. Static menu data is included but not a verified recreation. A minimal authentication server and optional SmartBlox transport hook are included; no persistent data store or authoritative gameplay server is included.

## Pass 5

PlayerState is the only authoritative player database. Static library data from the supplied private server is converted separately by `tools/import_server_static.py`. Install the original PlayerState Creator Store model, set its DefaultData module to require Pirates.DefaultData, and apply the configuration in [SETUP.md](SETUP.md). The server fails closed when the dependency or static data is missing. No SQLite player records or private server binaries are committed. The server validates and rate-limits every mutation, stages a clone and replaces the profile root once per accepted operation.

## Pass 4

Roblox-native AuthLogin RemoteFunction, SmartBlox documented API adapter, Player packet model, battle synchronization/positioning/dice state machine and preliminary packet-driven battle controls/dice display. SmartBlox's public repository has no module source; the library must be supplied separately. The client can authenticate and run its local preview without it. The small server script authenticates Roblox identity and provides a fixture player snapshot only; game systems are not server-authoritative yet.

## Pass 3

Added original HUD icon bindings, cached raft sprites and optional animated core dive unit, local move/remove/repair and inventory actions, a functional offline preview shop, and original TMX map rendering when the generated resources and uploaded atlas are available. Prices and transactions are local fixtures; no server was added. CI now validates Luau compilation, core store behavior and the Rojo build.

The full Pass 3 generated pack also includes two bitmap fonts, 154 distinct glyphs, five localization tables (5,995 entries), and five original TMX maps (20 layers). The checked-in data is still a subset; merge the generated pack before using the full original assets. Use `tools/upload_plan.py` to create a deduplicated upload CSV, fill in authorized Roblox asset IDs and run with `--apply ids.json` before `tools/asset_ids.py`.

## Full APK conversion (pass 2)

The separate generated resource pack from the supplied APK contains 96 menus, 59 templates, 90 animation files (355 compositions), 63 base-resolution atlases, 23 PSI definitions, 112 base-resolution images and 72 audio files. The pack is not committed in full; original media must be uploaded separately with appropriate rights. Merge the generated `src/Generated` folder and reports into this checkout, then map uploaded assets using `tools/asset_ids.py`. See the conversion report for missing images and unsupported non-animation binaries.

## Import assets

See [SETUP.md](SETUP.md) for exact commands, including the resumable Open Cloud uploader. The Pass 4 resource pack combines the generated modules, converter scripts and staged media.

Use HydraLuau's tools/convert.py to convert a local original resource tree into src/Generated. See the HydraLuau README for instructions. The checked-in subset is insufficient for original visuals; use the full pack for rotated cells and original data. Upload authorized media in Roblox Studio/Creator Dashboard, then enter the resulting IDs into src/AssetIds.luau using the original path as the key. Asset IDs are intentionally empty initially. Rojo doesn't upload image/audio media. No game artwork is bundled. Only publish assets you have rights to use.

This port has not been run inside Studio; please report runtime errors and layout differences.

For bulk ID mapping, save uploaded IDs in a local JSON object (path to numeric asset ID) and run `py tools/asset_ids.py ids.json --upload-files src/upload-files.json`. Omit the upload-files option if you used original logical paths directly.
