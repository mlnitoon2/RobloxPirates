# Raft Pirates — Roblox port

![Estimated client progress](https://img.shields.io/badge/Client_port-98%25-orange)

**Estimated client port progress: 98%.** See [scope and calculation](PROGRESS.md). This excludes the server and is not a verified parity score.

Raft Pirates, reconstructed for Roblox using HydraLuau. The repository remains named RobloxPirates. In-game branding retains the original Raft Pirates title. This is an in-development Roblox client and server, not a finished game.

## Naming

The game is **Raft Pirates**. `RobloxPirates` is only the repository and technical project identifier. Set the published Roblox experience title to Raft Pirates in Creator Dashboard; this repository does not change an existing published experience's metadata.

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
- Original menu, atlas, animation and particle metadata are imported by the pinned native-resource workflow. The full original resource pack is still needed for definitions absent from the native repository and for media asset IDs.
- Generic Menu Redux and AE playback supplied by HydraLuau, including the actual extracted diving robot tracks. Optional raft artwork rendering, parallax diving layers, sound hooks, and offline inventory/map/shop inspection panels.

Pass 5 replaces preview build objects and prices with the imported private-server catalogue. Server-backed construction, purchases, world state and tutorial progression are partially implemented. Snapshot battles are now available; live two-player combat, full progression and dynamic menus remain incomplete. Shop and inventory use PlayerState-backed data when the static pack is installed. Static menu data is included but not a verified recreation. PlayerState is required for persistence; the original combat backend and complete SmartBlox responses remain unfinished.

## Pass 23

Fixed merged atlas enumeration so original numbered animation frames remain discoverable, preserved per-cell image ownership, guarded missing title artwork and discovery animations, and added an offline asset readiness audit and regression tests. Updated bundled Hydra resource and managed music fixes. No developer products changed.

## Pass 22

Persistent snapshot reward receipts and cooldowns now share the live battle settlement path. A delayed failed remote response cannot clear a newer acknowledged action. Immediate tutorial flags, tutorial atlas images, auto-safe setting control and a fallback daring control are connected to the client. Auto-safe movement behavior itself still depends on recovered server rules. Vendored native script syntax, component size methods, WAV decoding, and native text opacity/position/clipping. No developer product changes.

## Pass 21

Battle packet decoding retains component targets, both raft damage fields, weapon IDs, result flags and retaliation state. Battle damage indicators display authoritative BP deltas and play original explosion compositions on destruction. Reselection previews now follow the selected surviving raft. Stale snapshot retreats are rejected. Vendored native bar/slider elements and the Hydra PCM reference mixer. No monetization changes.

## Pass 20

Discovery mode is accessible from the current-zone map, uses the existing authoritative discovery_goto command, displays the committed Barnacle Bill location composition, and returns to the map on exit. Map markers use the original raft/safe/sonar compositions where media IDs are installed; text markers remain as missing-art fallbacks. Discovery list layout is an adaptation, not recovered original XML. Vendored Hydra native swipe, numbered sprite-sheet animation, and scoped script updates. No monetization changes.

## Pass 19

Diving now follows the reconstructed native touch-down/drag/up/cancel state machine, with single-pointer ownership, held direction, release-to-surface and separate finish confirmation. The robot finish animation advances instead of freezing; the continuous rope uses the original atlas when available. Regression tests cover input and confirmation. The underlying minigame is still a reconstruction and server rewards remain authoritative. Vendored Hydra ARM RNG and particle/audio control improvements. No developer products changed.

## Pass 18

Retaliation advances the client protocol immediately even while dice playback is active; input remains gated by playback. Stale live retreat requests no longer close newer rounds, and finished matches require result acknowledgement. Settlement rejects duplicate raft IDs and nonintegral BP/material changes before mutation. Hydra's nested effect clocks, playback lifecycle and transition recovery are vendored. Added regression tests for delayed retaliation confirmation and invalid settlements. No developer products or reward formulas changed.

Live multi-raft combat now returns to selection after destruction when both fleets still have an operational raft. This follows the reconstructed C++ BattleModeState client transition; fleet exhaustion is the provisional server victory condition. Reselection is stance-aware and gated by the dice playback interval. Snapshot combat retains the supplied private-server rules.

## Pass 17

The Pass 17 resource archive includes 355 compositions from 90 binaries with verified original indices and flags, 154 unique alpha masks, five languages and all 275 logical media mappings. It overlays the checked-in metadata without deleting NativeResources. PlayerState replica acknowledgements now block stale repeat requests after an accepted mutation until the new revision arrives.

Implemented one bounded retaliation offer on retreat by the current attacker using the original gs_swap_stance and confirm_swap_stance packets. The opponent can decline or become attacker; the former attacker waits for confirmation, and outstanding uncommitted dice are discarded. One offer per encounter, the timeout and automatic readiness of the former attacker are provisional server policy. Native serialized composition indices and effect seek handling are now integrated. No developer products added.

## Pass 16

Native ARM disassembly recovered attack/defend dice configuration keys and repair/salvage quote arithmetic. See [native tuning notes](docs/NATIVE_TUNING.md). Imported 157 original English menu strings. Removed speculative automatic stance reversal after ordinary rounds.

Imported five original TMX maps (20 layers) into the committed resource set. The automatic attack/defend behavior is based on the original BattleBottomHud script: use the maximum permitted dice, wait for a valid turn, stop on rejection or stance change. The visual control remains provisional. Snapshot component tables are isolated from PlayerState data, and pending battle settlement is attempted in BeforeRelease. Hydra layer queries, loop clock, sound resume and raw crop validation are vendored. No developer products were added.

## Pass 15

The original BattleDiceSlider XML gives a limit of two BP per die, capped by the native total-dice function. Client and server enforce this BP limit with eight as a provisional cap. Health meters clip the original fill texture instead of stretching it. The pinned native-resource importer has committed 449 Luau resource files (55 menus, 46 templates, 62 atlases containing 819 unrotated cells, 84 image definitions, 44 animation groups containing 169 compositions, 23 PSI definitions and two nine-slice definitions). See src/Generated/native-resource-report.json. It retries concurrent branch updates without force-pushing. The full Pass 14 pack remains needed for the remaining definitions and media IDs. Hydra now supports pointer drag coordinates, effect intervals, particle path modes, sprite masks and centered particle drawing. No developer products were added.

## Pass 14

Repair-all restores damaged components and returns child BP updates. Salvage is restricted to wreckage, and removing a raft cannot disconnect the fleet (native CheckForHoles). The supplied server repairs for free and does not refund removal materials; the original gold/material formula has not been recovered. Six original templates and 23 atlas entries are committed, and the battle dice slider uses the original number and slider art with mouse/touch selection. Exact original BP-risk limits are unknown. Hydra menu scoping and targeted receivers are synced. Developer products are unchanged.

## Pass 13

Private-server dive info, dive collection and purchase result field schemas now use PlayerState-derived values. These are response bodies only; the original asynchronous extension command names and SmartBlox runtime integration still require verification.

Original stance-confirmation XML added and bound to battle readiness/retreat. Original ObjectSelectPopup and ObjectActionButton templates are used when installed from the generated resource pack; flip and unavailable artwork retain fallback controls. The new offline alpha-mask generator supports cropped sprite picking. All 154 unique generated masks (203 texture keys) are distributed in the Pass 13 resource pack rather than uploaded to Roblox.

Live stance switching now uses gs_swap_stance and confirm_swap_stance, preserves player/raft ownership across turns, and routes dice and damage by the current stance. Alternating after each non-terminal round is a provisional server policy, not verified original timing. Developer products are unchanged.

## Pass 12

Object selection now shows current/maximum BP, construction completion and Time Piece actions, move/flip, repair, and confirmed removal through existing PlayerState requests. This uses the shared original panel artwork but is a provisional selection layout; the original selection XML is not present in the committed generated resources. Select is the default ocean interaction, while choosing a blueprint activates Build.

Live battle placement now checks actual fleet overlap, wreckage-only contact and adjacent rafts, following the reconstructed C++ BattleShipPlacementSprite and BattlePlacementScreen implementations. The placement grid previews the two fleets and highlights contact; this is a provisional interface, not the original rendered fleet screen.

Live combat supports server-validated weapon and component targeting and selected weapon firing animations. Weapon classification and target preference are provisional adaptations using the static component IDs; exact original weapon characteristics remain unknown. Hydra's transformed picking and clipping utilities are vendored.

## Pass 11

Original battle positioning HUD and battle-over popup mounted through Hydra with native bindings and fallback controls when required art is missing. Daring and safe-water HUD actions now use the existing PlayerState-backed commands. Hydra world-space animation transforms are vendored.

Persistent live component damage and material plunder. Provisional allocation: operational components in persistent ID order absorb damage before the hull; ordinary materials transfer at 5% capped at 25 each, excluding premium and utility currencies. Both use the existing idempotent PlayerState round receipt. These formulas are not recovered original mechanics.

## Pass 10

Battle scenes render the selected rafts and their actual component definitions using the shared raft renderer; attack animations are selected only when an imported composition explicitly matches a firing action. Destroyed raft visuals, current BP and result gold are reflected in the UI. Hydra's new popup and effect APIs are vendored.

Live combat damage now updates each participant's original persistent raft IDs after every resolved round. The server retries the same round using a profile receipt to prevent duplicate rewards. A victory grants 25 gold (matching the existing snapshot reward) with a 60-second persistent reward cooldown. Plunder acknowledges the already-granted reward. Two independent PlayerState profiles cannot be committed atomically; a crash or profile unload during a partially committed round can leave asymmetric results. Studio persistence tests remain necessary.

## Pass 9

Restored original Raft Pirates title and branding. Normal HUD elements are mounted from the original XML when the full generated data and asset IDs are installed; safety, quest indicators, tutorial arrow and native menu actions are wired to PlayerState. Added blueprint footprint artwork and collision-aware construction placement preview. Menu dispatch is now cached and indexed through Hydra. Opt-in same-server live challenges now use synchronized two-player sessions, server-generated paired dice and original command names. This is a provisional adaptation of the snapshot damage rules, not recovered original live-combat logic; live damage and rewards are persisted through PlayerState as of Pass 10. Exact original HUD modes still require reconstruction and testing.

## Pass 8

Original six-tab shop layout adapted from tabbed_menu_blueprints.xml, tabbed_menu_inventory.xml and TabbedMenuItem.xml. Horizontal carousel, selected-item detail frame, ownership, zone locks, material requirements, purchase confirmation and PlayerState synchronization. Construction robot visuals/timers and battle healthbar artwork are now wired to state. The original XML event bridge and all original store categories still need more work; real-money purchases and live PvP are not implemented.

## Pass 7

All eight private-server static definition tables are now included in src/StaticData and mapped by Rojo. Their canonical checksums match the supplied RaftPrivate archive. The client has a dedicated controller and short entry point, clearly separated imports/state, and a battle lobby. Original title menu bindings and atlas-aware UI are now integrated through the updated Hydra. Sonar consumes a charge and returns nearby pirates to map markers. Additional original SFS build, repair, sonar, discovery and daring response shapes are implemented; SmartBlox itself is still not bundled. Snapshot combat follows the Python server: same-zone active opponents, server-generated dice, selected rafts, sync counters, 2.5-second playback gate, one-time PlayerState reward. It is not live two-player PvP; opponent data is a snapshot and is never modified.

## Pass 6

Direct PlayerState require and Init lifecycle on the server. PlayerDataService uses the documented Get, GetPath, Clone and Set APIs. Native remotes acknowledge revisions only; clients read the PlayerState Replica. Request validation and SmartBlox protocol handling live in separate server-only modules. Build completion and clock actions are exposed in the client. Descriptive service names and readable module layout are enforced separately from formatting.

## Pass 5

The native UI now sends GameRequest RemoteFunction actions and reads the PlayerState Replica; it no longer creates or changes fake local inventories. Fleet rendering uses the original asset paths and footprints. The client reuses grid visuals and coalesces camera redraws. A one-time/manual StyLua formatting workflow is included.

PlayerState is the only authoritative player database. Static library data is committed as of Pass 7. The importer is retained for future updates. Install the original PlayerState Creator Store model, set its DefaultData module to require Pirates.DefaultData, and apply the configuration in [SETUP.md](SETUP.md). The server fails closed when the dependency or static data is missing. No SQLite player records or private server binaries are committed. The server validates and rate-limits every mutation, stages a clone and replaces the profile root once per accepted operation.

## Pass 4

Roblox-native AuthLogin RemoteFunction, SmartBlox documented API adapter, Player packet model, battle synchronization/positioning/dice state machine and preliminary packet-driven battle controls/dice display. SmartBlox's public repository has no module source; the library must be supplied separately. SmartBlox is optional for the native Roblox UI transport; PlayerState and original static data are required. The Pass 5 server replaces the fixture snapshot and local mutations with authoritative PlayerState writes.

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
