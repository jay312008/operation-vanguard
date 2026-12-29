# Architecture — Operation Vanguard

## 1. System Overview

```mermaid
flowchart TD
    GM["GameManager (Autoload)"] --> Levels["Campaign Levels (3 .tscn)"]
    EB["EventBus (Autoload)"] <--> Player["PlayerController + WeaponController"]
    EB <--> Enemy["EnemySoldier Squad AI"]
    EB <--> MC["MissionController + ObjectiveTarget"]
    EB --> HUD["HUD / End Screen"]
    SM["SettingsManager (Autoload)"] --> Player
    SM --> AM["AudioManager (Autoload)"]
    CL["CollisionLayers (Autoload)"] --> Player
    CL --> Enemy
    CL --> Levels
```

## 2. Directory Layout
- `assets/characters/soldier/` — `NPC_soldier.fbx`, 10 textures, and 6 Mixamo clips (`animations/`).
- `assets/weapons/` — `Rifle_01.fbx`, `Pistol_01.fbx`, `FP_Arms.fbx`, animations, and Quaternius `Shotgun_1.glb`.
- `assets/environment/` — Quaternius CC0 buildings, tanks, crates, barrels, tower, radio, bonfire (`models/`), Kenney blockout textures (`textures/`), and day panorama (`skybox/`).
- `assets/audio/` — Real FPS WAV/OGG SFX (`weapons/`, `player/`, `combat/`) + synthesized tactical feedback (`generated/`).
- `data/` — `WeaponData` and `MissionData` `.tres` definitions.
- `scripts/core/` — Autoload singletons (`CollisionLayers`, `EventBus`, `SettingsManager`, `AudioManager`, `GameManager`).
- `scripts/player/`, `scripts/combat/`, `scripts/ai/`, `scripts/mission/`, `scripts/ui/` — Domain-isolated gameplay modules.
- `scenes/` — Packed scenes matching script domains.
- `tests/` — `inspect_assets.gd` (rig/AABB inspector) and `smoke_test.gd` (automated headless verification).

## 3. Physics Collision Matrix (`CollisionLayers`)

| Bit | Name | Purpose |
|---|---|---|
| `1` | `World` | Terrain, CSG architecture, static prop trimesh colliders, explosive barrels |
| `2` | `Player` | Player `CharacterBody3D` |
| `4` | `Enemy` | Enemy `CharacterBody3D` |
| `8` | `Hitbox` | Skeletal `EnemyHitbox` `Area3D` (`HEAD` 2.5×, `BODY` 1.0×) |
| `16` | `Interactable` | Objective terminals, C4 relays, extraction zones, resupply pickups |
| `32` | `Projectile` | Physics `FragGrenade` bodies |

## 4. Rigging & Mixamo Animation Pipeline
- `NPC_soldier.fbx` imports with a 65-bone Mixamo skeleton (`mixamorig_Hips`, `mixamorig_Head`, `mixamorig_RightHand`), facing `+Z` natively (rotated `180°` Y in `enemy_soldier.tscn` to face Godot's `-Z` forward axis; `y = 0.017` grounds boots flush).
- `EnemySoldier._setup_animations()` builds a shared static `AnimationLibrary` (`"soldier_clips"`) from the 6 standalone Mixamo FBX clips (`idle`, `run`, `fire`, `hit`, `die_1`, `die_2`).
- `idle` and `run` loop linearly; horizontal X/Z keyframes on `Skeleton3D:mixamorig_Hips` are stripped from `run` so locomotion is driven solely by `CharacterBody3D` + `NavigationAgent3D`.
- `BoneAttachment3D` mounts `Rifle_01.fbx` (with `MuzzleLight`) on `mixamorig_RightHand` and the `2.5×` headshot sphere `Area3D` on `mixamorig_Head`.

## 5. Environment Collision & Navigation Strategy
- Quaternius `.glb` props ship without physics shapes. `LevelBuilderBase` walks `WorldProps` on `_ready()`, generating `StaticBody3D` + trimesh `CollisionShape3D` nodes on `CollisionLayers.WORLD`.
- Each level places arena geometry inside `NavigationRegion3D` and bakes the navmesh asynchronously on launch (guarded against headless display servers); `EnemySoldier` steers via `NavigationAgent3D` with a direct steering fallback if a path is unavailable.

## 6. Headless Particle & Material Safety
- All sparks, blood bursts, fireballs, and smoke use `CPUParticles3D` for universal compatibility across Forward+, Compatibility, and headless runs.
- `WeaponController._ensure_albedo()` checks imported FBX surfaces and binds the matching albedo PNG whenever an FBX omits material texture assignments.
