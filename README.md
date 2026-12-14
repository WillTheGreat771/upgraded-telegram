# Parkour Spiral — Rojo + Git Source Repository

Code-first Roblox **Parkour Spiral** project synced into the **Working ffa** Roblox Studio place (`placeId: 106938645752168`, `universeId: 10782305553`).

## Project Structure

- `default.project.json` — Scripts-only Rojo 7 overlay (`$ignoreUnknownInstances: true` preserves Studio's 3D map, meshes, lighting, and colliders untouched).
- `aftman.toml` — Pins Rojo `7.4.4`.
- `src/shared/` -> `ReplicatedStorage`
  - `AssetIds.luau` — Uploaded Roblox `rbxassetid://` references
  - `BSLLightingSetup.luau` — BSL-inspired lighting, skybox, atmosphere, and clouds setup
  - `ParkourConfig.luau` — Stages, items, cases, quests, and tuning constants
  - `ParkourToolBuilder.luau` — Block and sword tool + first-person viewmodel builder
- `src/server/` -> `ServerScriptService`
  - `ParkourServer.server.luau` — Core progression, checkpoints, shops, quests, rebirths, and data persistence
- `src/client/` -> `StarterPlayer.StarterPlayerScripts`
  - `ParkourClient.client.luau` — Client gameplay loop, input, camera, audio, and particles
  - `ParkourUI.luau` — HUD, settings, shop, progress bar, and modals
  - `LeafWindController.client.luau` — World-space BSL leaf and plant wind animation
  - `ViewmodelController.luau` — First-person blocky arms and held item viewmodel
- `src/character/` -> `StarterPlayer.StarterCharacterScripts`
  - `ParkourAnimate.client.luau` — Custom Motion+ R15 movement animation controller
- `tools/` — Offline Python/Blender asset generation, rigging, and Roblox Open Cloud upload scripts (`tools/manifests/` holds generated asset ID manifests).

## Syncing to Roblox Studio (`rojo serve`)

1. Open a terminal in `C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral` and run:
   ```powershell
   rojo serve default.project.json
   ```
2. In Roblox Studio (**Working ffa**), open the **Rojo** plugin and click **Connect** (`localhost:34872`).
3. Any edits in `src/` sync live into Studio without touching the 3D map or lighting objects.

## Git Version Control & Rollbacks

Every feature or fix is committed on `main`. Useful commands:

- View commit history:
  ```powershell
  git log --oneline
  ```
- Safely undo a specific commit while keeping history:
  ```powershell
  git revert <commit-hash>
  ```
- Reset working tree to an earlier commit (discards later local changes):
  ```powershell
  git reset --hard <commit-hash>
  ```
