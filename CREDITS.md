# Credits & Asset Licenses

All third-party assets used in **Operation Vanguard** retain their original licenses:

| Asset Group | Source | License | Local Path |
|---|---|---|---|
| Tactical Soldier mesh (`NPC_soldier.fbx` + textures) | Sketchfab British Soldier via `SummerEngine/template-3d-fps-simple-animated-npc` | CC BY 4.0 (source model) / Mixamo terms (rig) | `assets/characters/soldier/` |
| Soldier shooter animations (`rifle_aiming_idle`, `rifle_run`, `firing_rifle`, `hit_reaction`, `dying`, `dying_2`) | Basic Shooter Pack / Mixamo via `SummerEngine/template-3d-fps-simple-animated-npc` | Adobe Mixamo terms | `assets/characters/soldier/animations/` |
| `Rifle_01`, `Pistol_01`, `FP_Arms` models, textures & FBX anims | PSX-Weapons Assets Free Pack via `SummerEngine/template-3d-fps-simple-animated-npc` | Custom free-use terms (no resale) | `assets/weapons/{rifle,pistol,arms}/` |
| Rifle shooting segments WAV (`rifle_shooting_segments.wav`) & `MuzzleFlash.png` | `SummerEngine/template-3d-fps-simple-animated-npc` | CC0 (audio) / Free-use (VFX) | `assets/audio/weapons/`, `assets/vfx/` |
| Day skybox (`skybox_day.png`), ground grass (`ground_grass.png`), Prototype blockout textures | Kenney & Godot Asset Library #781 via `SummerEngine/template-3d-fps-simple-animated-npc` | CC0 1.0 | `assets/environment/{skybox,textures}/` |
| Weapon, footstep, explosion, door SFX & bullet/blood/muzzle decals | `bukkbeek/GodotFPS-Template` | MIT License (code/template) / Pixabay SFX | `assets/audio/{weapons,player,combat}/`, `assets/vfx/` |
| `Shotgun_1.glb` & environment models (buildings, tanks, watchtower, crates, barrels, propane tank, radio, bonfire, props) | Quaternius via `trebeljahr/quaternius-showcase` | CC0 1.0 Universal | `assets/weapons/shotgun/`, `assets/environment/models/` |
| Tactical UI, hitmarker, headshot dink, shotgun blast, grenade, C4 beep, radio squelch, NVG whine, melee & hurt WAVs | Procedurally synthesized in Python stdlib (`wave`/`math`/`struct`) for Operation Vanguard | MIT / Original | `assets/audio/generated/` |
| Operation Vanguard GDScript architecture, scenes, shaders/UI & docs | Original project code | MIT License | `scripts/`, `scenes/`, `data/`, `docs/` |

> **Important License Note:** Per the upstream `SummerEngine` manifest, Mixamo animations and the PSX-Weapons free pack permit game project usage but prohibit standalone redistribution/resale as raw asset packs. Always review upstream terms before commercial release.
