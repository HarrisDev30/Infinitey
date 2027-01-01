# MAP.md — Live Game Notes

## Environment
- PlaceId: `5777228223`
- GameId: `1235188606`
- JobId (observed): `5e1fe164-8e6a-448f-88a8-8899ccd3ca89`
- Player: `boy_pablo30`
- Executor: `Delta 1.2.750.2046` via `infinitey` bridge on `0.0.0.0:38451`
- Measured `Humanoid.HipHeight`: `2.558485746383667`
- Measured `HumanoidRootPart.Size`: `(1.80, 1.86, 0.95)` (feet-to-root offset ~`3.49` studs)
- Active seat observed: `Workspace.Characters.boy_pablo30.Dragons.1.Seat`
- Mounted model measured: `Workspace.Characters.boy_pablo30.Dragons.1` (`PrimaryPart: HumanoidRootPart`, `pivotPos: (69.02, 4.94, 585.30)`, `bbCenter: (71.40, 5.86, 590.32)`, `bbSize: (38.80, 8.85, 32.99)`, `pivotToBottom: 3.51` studs)

## Workspace.Interactions.Nodes
Observed child folders and counts:
- `Fishing(0)`
- `Resources(10)`
- `Destructibles(14)`
- `Mobs(0)`
- `CurrencyNodes(31)`
- `Treasure(8)`
- `EventEggs(22)`

## Treasure / Chests
- All 8 slots under `Workspace.Interactions.Nodes.Treasure` carry CollectionService tag `TreasureChestPosition` (`outsideTaggedCount: 0`).
- Slot attributes observed: `PresentVariant`, `PresentWrapMaterial`, `PresentRibbonColor`, `PresentWrapColor`.
- Slots without spawned chest models contain only `Box:Motor6D`: `13` (`GreenGold` / `Wood`), `14` (`RedGreen` / `Wood`), `17` (`RedGreen` / `Wood`), `8` (`RedSilver` / `Wood`), `16` (`BlueIce` / `Snow`).
- Active `WinterChest` models observed (3):
  - Node `12` (`BlueIce` / `Snow`): `Workspace.Interactions.Nodes.Treasure.12.WinterChest`, pivot `(-417.38, 166.14, 764.27)`, bbox center `(-417.60, 171.17, 764.33)`, size `(14.93, 17.48, 14.93)`, `bbBottomY: 162.43`, `bbTopY: 179.91`, `HP: 45/45`, `Dead.Value: false`.
  - Node `5` (`BlueIce` / `Snow`): `Workspace.Interactions.Nodes.Treasure.5.WinterChest`, pivot `(954.77, 135.08, 992.43)`, bbox center `(955.57, 140.06, 992.49)`, size `(14.93, 17.48, 14.93)`, `bbBottomY: 131.32`, `bbTopY: 148.80`, `HP: 45/45`, `Dead.Value: false`.
  - Node `11` (`RedSilver` / `Wood`): `Workspace.Interactions.Nodes.Treasure.11.WinterChest`, pivot `(98.42, 153.25, 1272.38)`, bbox center `(98.39, 158.29, 1272.36)`, size `(14.93, 17.48, 14.93)`, `bbBottomY: 149.55`, `bbTopY: 167.03`, `HP: 45/45`, `Dead.Value: false`.
- Internal children of `WinterChest` include `PrimaryPart = HumanoidRootPart` (`Size: 14.1, 7.4, 14.1`, `CanCollide: true`), `Health` (`IntValue`), `MaxHealth` (`IntValue`), `Dead` (`BoolValue`), `Box:MeshPart`, `Lid:MeshPart`, `BoxRibbon:MeshPart`.
- No `ProximityPrompt`, `ClickDetector`, or `TouchTransmitter` found on any of the 3 `WinterChest` models.

## Matched Remotes (24 total matching `chest` / `treasure` / `present` / `destruct` / `reward` in `ReplicatedStorage`)
- `ReplicatedStorage.Remotes.TreasureChestDropsRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.UnlockTreasureChestRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.ClientDestructibleHitRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.DestructiblesReplicateDamageRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.PresentOpenedRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.PresentClaimRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.PresentDroppedRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.OpenIntroPresentRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.OpenTreePresentRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.AirdropPersonalPresentRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.SpawnDeliveryPresentRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.PickUpDeliveryPresentRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.MergePresentsRemote` (`RemoteFunction`)
- `ReplicatedStorage._replicationFolder.GuildWarsService.GuildWarsRandomEvents.ClaimRewardRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.ClaimSubscriptionRewardsRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.DefendTheWorkshopClaimRewardRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.DefendTheWorkshopRewardsRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.RecieveRewardsDragonflightRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.EndMinigameRewardsRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.GetMinigameRewardRemote` (`RemoteFunction`)
- `ReplicatedStorage.Remotes.SendMinigameRewardsRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.ClaimUGCShopRewardRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.ClaimGuildRewardRemote` (`RemoteEvent`)
- `ReplicatedStorage.Remotes.PurchaseGuildRewardRemote` (`RemoteEvent`)

## Other Remotes Observed Earlier (from truncated `get_remotes(limit=100)`)
- `ReplicateTeleportPosition` (`RemoteEvent`)
- `UnanchorCharacterFromSpawn` (`RemoteEvent`)
- `PrepareTeleportRemote` (`RemoteEvent`)
- `TeleportFailedRemote` (`RemoteEvent`)
- `WorldTeleportRemote` (`RemoteFunction`)
- `GetTeleportRemote` (`RemoteFunction`)
- `GameEnvironmentTeleportRemote` (`RemoteFunction`)

## Scripts
- `chest_tp.lua` — Saved to `D:\Projects\infiyeiled\chest_tp.lua` and `infinitey_scripts/chest_tp.lua` (exposes `getgenv().ChestTool`).

## Unverified / Pending
- Exact arguments and handler scripts for `UnlockTreasureChestRemote`, `TreasureChestDropsRemote`, and `ClientDestructibleHitRemote`.
- Whether `Workspace.Interactions.Nodes.Treasure` contains non-`WinterChest` models in other events/worlds.
- Live in-game execution of `ChestTool.teleportToNearest()`, `ChestTool.teleportToNode(...)`, and `ChestTool.visitAll(...)` (note: `mode = "side"` currently sizes clearance from the chest bounds only, not the mounted dragon's `38.80 x 32.99` footprint; default `mode = "top"` clears `pivotToBottom: 3.51` cleanly).
