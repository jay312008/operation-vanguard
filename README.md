# Operation Vanguard

A 3-mission Call of Duty–style tactical first-person shooter campaign built in **Godot 4.6** (`format=3` scenes, compatible with Godot 4.4–4.8+), using real open-source rigged & Mixamo-animated 3D soldiers, FPS weapons, Quaternius CC0 environments, Kenney textures, and pooled tactical audio.

## Quick Start

1. Open **Godot 4.4+** (developed and headlessly verified on **Godot 4.6.3-stable**).
2. Click **Import** and select `project.godot` inside `operation-vanguard/`.
3. Let Godot import the `.fbx`/`.glb`/`.png`/`.wav`/`.ogg` assets.
4. Press **F5** to launch the Tactical Main Menu and deploy into **OP DAYBREAK**, **OP IRONCLAD**, or **OP BLACKOUT**.

## Campaign Operations

| # | Codename | Location | Lighting | Objectives |
|---|---|---|---|---|
| 01 | **OP DAYBREAK** | Urban Outpost | Daylight Panorama | Clear patrol → Destroy comms relay → Repel reinforcement squad → Extract |
| 02 | **OP IRONCLAD** | Cargo Depot | Golden-Hour Dusk | Hack Intel A → Hack Intel B (flanking rushers) → Defeat Ironclad Commander → Extract |
| 03 | **OP BLACKOUT** | Night Citadel | Moonlit Night Ops (NVG) | Plant C4 on Radar Alpha → Plant C4 on Radar Bravo → 45s Helipad extraction holdout |

## Controls

| Key | Action |
|---|---|
| `WASD` | Move |
| `Space` | Jump |
| `Shift` | Tactical Sprint |
| `C` / `Ctrl` | Crouch (or **Crouch-Slide** while sprinting) |
| `LMB` | Fire |
| `RMB` | Aim Down Sights (ADS) |
| `R` | Reload |
| `1` / `2` / `3` / Wheel | Switch Weapon (`M4A1` / `M9` / `M870`) |
| `G` | Throw Frag Grenade |
| `V` | Tactical Melee |
| `E` | Interact / Hold to Plant C4 or Hack Intel |
| `N` | Toggle Night Vision Goggles (NVG) |
| `Esc` | Pause / Resume & Inline Settings |

## Key Features

- **Real Rigged & Animated Characters:** 65-bone Mixamo soldier (`NPC_soldier.fbx`) driven by 6 imported shooter clips (`rifle_aiming_idle`, `rifle_run`, `firing_rifle`, `hit_reaction`, `dying`, `dying_2`) with root-motion stripping, `BoneAttachment3D` rifle mount, and skeletal headshot hitbox (`2.5x` multiplier).
- **3 Data-Driven Weapons:** `M4A1 Carbine` (full-auto, 30/150), `M9 Tactical` (semi-auto, 12/72), `M870 Breacher` (8-pellet pump shotgun, 6/30) defined via `WeaponData` `.tres` resources.
- **Tactical Combat Loop:** Dynamic crosshair & recoil spring recovery, hitmarkers (white hit / gold headshot / red kill), bullet tracers, decals, `CPUParticles3D` sparks/blood/explosions, shootable hazard barrels, frag grenades with LOS blast falloff, regenerating health, and resupply pickups.
- **Squad AI:** 3 archetypes (`RIFLEMAN`, `RUSHER`, `COMMANDER` with boss HP bar), line-of-sight + hearing detection, squad alert propagation, `NavigationAgent3D` steering, burst fire, and ammo drops.
- **Studio Architecture:** Decoupled `EventBus`, `CollisionLayers`, `SettingsManager`, `AudioManager` (pooled 2D/3D + segmented rifle fire), `GameManager`, and automated headless verification (`tests/smoke_test.gd`).

## Automated Verification

```bash
godot --headless --path . --import --quit
godot --headless --path . --script res://tests/smoke_test.gd
```

See [docs/GDD.md](docs/GDD.md), [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), and [CREDITS.md](CREDITS.md) for full details.
