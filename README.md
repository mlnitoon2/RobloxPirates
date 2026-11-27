# RobloxPirates

Client-only Roblox reconstruction of Raft Pirates, built with HydraLuau. This initial pass is an interactive offline preview, not a finished game.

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
- Generic Menu Redux and AE playback supplied by HydraLuau.

The three build objects and prices/statistics are preview fixtures, not recovered server data. The original shop, world data, tutorial, combat, progression, dynamic menu events and multiplayer are not implemented here. Static menu data is included but not a verified recreation. No server, data store, auth or RemoteEvents are included.

## Import assets

Use HydraLuau's tools/convert.py to convert a local original resource tree into src/Generated. See the HydraLuau README for instructions. The provided metadata uses nonrotated base-resolution cells; regenerate with image staging to include rotated cells. Upload authorized media in Roblox Studio/Creator Dashboard, then enter the resulting IDs into src/AssetIds.luau using the original path as the key. Asset IDs are intentionally empty initially. Rojo doesn't upload image/audio media. No game artwork is bundled. Only publish assets you have rights to use.

This first pass has not been run inside Studio; please report runtime errors and layout differences.

For bulk ID mapping, save uploaded IDs in a local JSON object (path to numeric asset ID) and run `py tools/asset_ids.py ids.json --upload-files src/upload-files.json`. Omit the upload-files option if you used original logical paths directly.
