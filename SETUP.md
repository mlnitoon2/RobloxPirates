# Raft Pirates — Roblox setup

This guide covers the current Roblox port; the Pass 17 resource archive remains the complete separate media bundle. No separate native Raft Pirates server, external TCP port, or real Roblox password is needed to run the local preview. Roblox Studio integration and actual media uploads have not been tested by the project yet.

## 1. Prerequisites

- Windows, Git, Roblox Studio and Python 3.10+ (Python launcher: `py`).
- [Rojo 7](https://github.com/rojo-rbx/rojo/releases) CLI on PATH and the matching Studio plugin. Install the plugin via `rojo plugin install` if supported by your CLI or follow [Rojo installation](https://rojo.space/docs/v7/getting-started/installation/).
- Optional: LLVM clang-format for C++ tools and [StyLua](https://github.com/JohnnyMorganz/StyLua) for Luau.
- A Roblox experience owned by the user/group that will own the media. Only use assets you have rights to upload.

Open PowerShell in a workspace directory:

```powershell
git clone https://github.com/mlnitoon2/RobloxPirates.git
cd RobloxPirates
rojo --version
py --version
py -m pip install Pillow requests
```

HydraLuau is already vendored. Do not clone HydraLegacy or install Visual Studio unless you are building the separate native C++ exporter. To develop HydraLuau itself, clone it beside this repo and run `.\tools\sync-hydra.ps1` after updating it.

## 2. Install the complete converted resource pack

Use the Pass 17 consolidated resource bundle supplied with the pass (RobloxPirates-pass17-resources.zip). It contains generated Luau metadata, the staged base-resolution PNG/audio files, conversion reports and the original-archive conversion scripts; it does not contain a complete copy of this Git repository. The bundle is distributed separately, not stored in Git.

From the RobloxPirates directory, replacing the download path as needed:

```powershell
Expand-Archive "$HOME\Downloads\RobloxPirates-pass17-resources.zip" -DestinationPath . -Force
Test-Path .\src\Generated\init.luau
Test-Path .\src\upload-files.json
Test-Path .\staging
```

All three Test-Path commands should return True. Do not delete src/Generated before extracting: the Pass 17 archive preserves the repository init.luau overlay and NativeResources subdirectory. It adds all 355 original indexed compositions, five language tables, masks and staged media. The repository also has a pinned native-resource importer; its imported subset does not replace the complete archive or upload media to Roblox. Rojo syncs the generated ModuleScripts, not PNGs, PVR files or audio.

### Alternatively regenerate from the source archive

The bundle includes the Python tools. Run these from the repository root, replacing the source path with your authorized original APK or ZIP that contains an assets/ directory directly at its root.

```powershell
$archive = "$HOME\Downloads\android-comsixwavesraftpirates-0.apk(9).zip"
py tools/convert_archive.py $archive src/Generated --stage staging
py tools/extend_resources.py $archive src/Generated
py tools/extend_maps.py $archive src/Generated
```

Read `src/conversion-report.json`. The original base-resolution archive conversion covers 96 menus, 59 templates, 90 AE animation binaries (355 compositions), 63 atlases, 23 particle definitions, two bitmap fonts, five languages and five TMX maps. High-resolution @2x variants are not necessary for the 640x400 runtime and are not included in the default upload plan. Four non-animation .bin files have no decoder and two atlas image references are missing from the supplied archive. Those must be reconstructed or replaced with authorized equivalents separately; do not invent asset IDs.

## 3. Upload media automatically (recommended)

The full set includes image atlases, standalone images, unpacked rotated cells and sound/music. Animation data, menu data, maps, localization and bitmap font metrics are code modules and do not need separate Roblox asset uploads.

1. Open [Roblox Creator Dashboard](https://create.roblox.com/), create or select your experience, and identify the owning **user ID** or **group ID** (not the place or universe ID).
2. In the Creator Dashboard's Open Cloud/API keys section, create an API key for that owner with Assets read/write permissions (asset:read / asset:write where shown). Restrict its allowed IP addresses as appropriate. Never paste it into Studio, GitHub, a ModuleScript or chat. Follow [Roblox's official Assets API guide](https://create.roblox.com/docs/cloud/guides/usage-assets).
3. Run the following dry run, substituting your numeric Roblox user ID. For a group-owned experience, use `--group-id` instead of `--user-id`.

```powershell
py tools/upload_assets.py --user-id 123456789
```

The dry run validates the staged files and prints the upload plan without creating anything. To authorize actual uploads, set the key in your current PowerShell session and explicitly use --upload. Enter your own key locally.

```powershell
$secureKey = Read-Host "Open Cloud API key" -AsSecureString
$env:ROBLOX_API_KEY = [System.Net.NetworkCredential]::new("", $secureKey).Password
py tools/upload_assets.py --user-id 123456789 --kind image --upload --max-new 25
```

Repeat the same image command until the image queue is complete. Then run audio:

```powershell
py tools/upload_assets.py --user-id 123456789 --kind audio --upload --max-new 10
```

Repeat according to your account's upload quota. Roblox may reject, moderate, delay or impose upload limits on files, especially audio. Stop on quota/auth errors. Review a failed operation and use --retry-failed only after fixing the cause; an uncertain POST is intentionally not automatically retried. The script stores content-hash checkpoints in asset-upload-state.json and logical resource IDs in ids.json. Keep those files locally; resuming the same owner avoids unnecessary duplicate uploads. Existing authorized asset IDs can also be entered into ids.json.

After uploads finish:

```powershell
py tools/asset_ids.py ids.json --upload-files src/upload-files.json
Remove-Item Env:ROBLOX_API_KEY
```

This writes src/AssetIds.luau. The runtime uses rbxassetid:// IDs and atlas cropping, not your local filesystem. Some uploaded audio requires explicit experience permission in Creator Dashboard; grant the owning experience access, and check moderation before publishing. Do not upload assets without appropriate rights. The API key is not needed in-game.

### Check asset readiness

Run this after conversion and ID mapping:

```powershell
py tools/audit_assets.py --report asset-readiness.json --require-complete
```

This reports missing staged files and IDs without uploading anything. A passing audit does not prove Roblox moderation, experience permissions or playback. Run the Studio playthrough below to verify those.

### Manual alternative

```powershell
py tools/upload_plan.py src/upload-files.json uploads.csv
```

Use the CSV's file column to locate files inside staging. Upload authorized images and audio in Studio Asset Manager or Creator Dashboard. Fill asset_id with the numeric **image** ID (not the decal wrapper ID) or audio ID. Then:

```powershell
py tools/upload_plan.py src/upload-files.json uploads.csv --apply ids.json
py tools/asset_ids.py ids.json --upload-files src/upload-files.json
```

## 4. SmartBloxServer (SFS2X-compatible Roblox networking)

Upstream: https://github.com/MSM-Extensions/SmartBloxServer

At the inspected upstream commit d308b2456f13b07c481fe775060ca45b9bca79e2, GitHub contains only a README and LICENSE and no release files. The documented API is integrated, but the actual modules have to be obtained from the upstream maintainer or an authorized copy. Do not download an unrelated model.

Place the actual modules in vendor/SmartBlox (mapped by Rojo to ReplicatedStorage.SmartBlox). Expected hierarchy:

```text
vendor/SmartBlox/
  SmartBloxClient.luau
  SmartBloxServer.luau
  Types/
    SmartBloxObject.luau
    SmartBloxArray.luau
    Enums/
      SmartBloxEvent.luau
    ... upstream dependencies
```

If supplied as a Studio model, export the actual source as Rojo-compatible scripts, maintaining the hierarchy. A ModuleScript folder with child modules needs init.luau. The client and server use SmartBloxClient.Init(), SmartBloxServer.Init(), USER_LOGIN, login(), send(), addRequestHandler(), and the typed object API described upstream.

SmartBlox is optional for the native Roblox UI, which uses the GameRequest RemoteFunction and PlayerState replica. The PlayerState model and static data are mandatory. Installing SmartBlox enables its login, library/snapshot adapter and partial gameplay acknowledgements, not a complete original multiplayer server.

AuthLogin is a Roblox RemoteFunction. The client calls InvokeServer(LocalPlayer.Name, LocalPlayer.Name). The server checks both placeholders against the actual Player supplied by Roblox and identifies sessions by UserId. These are not real passwords and must never be used for external authentication.

## 4a. PlayerState and original server static data (required since Pass 5)

Install the [official PlayerState model](https://create.roblox.com/store/asset/81270276118852/PlayerState-Player-Data-Manager) into Studio. Move the complete model to ReplicatedStorage.Libraries.PlayerState, preserving its original modules and bundled libraries. Rojo's Libraries folder preserves manually installed children. No unofficial substitute is bundled.

Replace the model's DefaultData ModuleScript source with:

```lua
return require(game:GetService("ReplicatedStorage").Pirates.DefaultData)
```

In the existing PlayerStateConfig, preserve all unrelated defaults and set Server.Profile.Template to DefaultData as documented. Set Server.DataStore.Name to RunService:IsStudio() and "RaftPirates_DEV_v1" or "RaftPirates_PROD_v1", Scope to RunService:IsStudio() and "Testing" or "Production", Server.Leaderboard.Enabled to false. Define local RunService = game:GetService("RunService") at the top. Testing uses ProfileStore.Mock; live data is separate. Do not enable legacy migration or use a live profile for Studio tests. The starter 99,999 material values are copied from the development server; review them before publishing.

The eight static tables are already in the repository as of Pass 7. No static-data ZIP import is required. To regenerate them from a newer authorized server archive (never SQLite saves):

```powershell
py tools/import_server_static.py "$HOME\Downloads\RaftPrivate(1).zip"
```

Do not overwrite the current committed data with an older pack unless deliberately reverting the static definitions. The server requires PlayerState at the documented require path; all eight original static tables are committed. Startup fails explicitly if either is missing; it does not fall back to fake persistence. PlayerState.Init runs once per join, and gameplay remotes return acknowledgements while PlayerState Replica synchronizes the saved data. PlayerState owns session locking, reconciliation, autosaving and shutdown saving. SmartBlox is optional for the existing Roblox-native GameRequest transport.

## 5. Open in Roblox Studio

From PowerShell:

```powershell
rojo build -o RobloxPirates.rbxlx
rojo serve
```

Leave rojo serve running. Open RobloxPirates.rbxlx in Studio, insert the PlayerState model and apply section 4a if it is not already in that place, then open the Rojo plugin and connect to localhost:34872. Confirm the Explorer shows ReplicatedStorage.Hydra, Pirates, Generated, AssetIds and SmartBlox; StarterPlayerScripts.PiratesClient; ServerScriptService.PiratesServer.

Click **Play** (not Run, which has no LocalPlayer). Click Set Sail. AuthLogin is created on the server. The title opens the client preview on successful login. With the original SmartBlox package installed and initialized successfully, ReplicatedStorage's PiratesSFSAvailable attribute is true; otherwise it is false and the native Roblox GameRequest transport remains available.

For multiplayer networking tests, use Studio's Server & Clients test mode. Test login, building, purchases, salvage and PlayerState isolation for each client. Full multiplayer combat remains incomplete.

## 6. Publish and test

Use File > Publish to Roblox As to publish to the intended experience; keep it private during development. Ensure the same owner owns the uploaded art or has granted asset permissions. Launch the published experience after moderation. Check Studio Output or Developer Console for missing asset permissions, errors or failed login.

The raft, blueprints and shop now use the imported private-server definitions. Battle packets and a preliminary packet-driven battle screen are implemented, but the complete combat scene, authoritative game server and original account progression are incomplete. Do not treat this build as release-ready.

## 7. Code formatting and verification

Both projects include .clang-format and stylua.toml. clang-format applies to C/C++ (HydraLuau's exporter), not Luau. For HydraLuau run:

```powershell
Get-ChildItem .\tools\exporter -Recurse -Include *.cpp,*.h | ForEach-Object { clang-format -i $_.FullName }
stylua --syntax Luau src tests demo.client.luau
```

For RobloxPirates, format authored scripts only (not the generated data or vendored upstream libraries):

```powershell
stylua --syntax Luau src/Pirates src/client.client.luau src/server.server.luau tests
```

GitHub Actions compiles Luau, runs pure logic tests and attempts a Rojo build. The workflow is not a substitute for real Studio integration testing.

## Pass 13 resource pack

Extract `RobloxPirates-pass13-generated.zip` into the repository root, replacing `src/Generated` files. It includes the original converted menus/templates and 154 alpha masks covering 203 image paths. To regenerate masks from your staged media: `py -m pip install Pillow` then `py tools/alpha_masks.py src/upload-files.json staging src/Generated`. The media asset ID upload step remains required; no developer products were added.

## Pass 14

The Pass 13 generated pack is compatible with Pass 14 (extract only `src/Generated`); converted media remains separate. Original artwork IDs still need installing. No monetization changes.

## Developer products

Create the consumable diamond, gold and fixed-material packs in Creator Dashboard using the suggested prices in `src/Pirates/DevProducts.luau`. Set each DevProductID to its actual ID. The local playtest updater merges catalogue changes and preserves nonzero product IDs by product name. Gold packs exchange diamonds using the original catalogue. The Robux prompt shows the actual Roblox price; the configured price is a suggested setup value. No random paid packs are sold directly. Keep IDs at 0 until the receipt flow is tested in a private published experience. The server requires PlayerState.GetProfile and ProfileStore.LastSavedData to verify a saved receipt before returning PurchaseGranted. Confirm purchase, rejoin persistence, duplicate receipt handling, and unavailable-product behavior before public sales.

## Gamepasses, codes and ghost battles

Set GamePassID in src/Pirates/Gamepasses.luau and create the corresponding passes at the suggested prices. The updater merges configured IDs by name. VIP adds 25% to earned gold (rounded down), not purchased gold or fixed promo grants. Double Dive doubles duration and salvage. Repair All is a consumable product delivered outside active combat. WELCOME is a one-time server code configured in src/Server/Codes.luau.

Open-water fleets are cached as attackable ghost copies for up to seven days in MemoryStore. Ghost fights use the existing server-authoritative snapshot battle, do not damage the real owner's inventory, and are labeled Ghost. Live captains still support live challenges. Studio keeps an in-memory copy only. The cache is bounded and refreshed on a shared interval; it is not permanent offline storage. Load test published servers before raising maximum players.
