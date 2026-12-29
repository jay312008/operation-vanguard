# Game Design Document — Operation Vanguard

## 1. Pillars
1. **Snappy Modern-Military Gunplay:** Low-latency hitscan ballistics, ADS zoom + spread tightening, tactile recoil kick, crisp hitmarkers (hit/headshot/kill), and punchy segmented audio.
2. **Readable Tactical Combat:** Distinct silhouettes & color accents for cover, objectives, explosive barrels, resupply kits, and enemy archetypes (Rifleman, Rusher, Armored Commander).
3. **Escalating 3-Mission Campaign:** Distinct time-of-day mood and objective mechanics across daylight urban combat, dusk cargo depot infiltration, and moonlit night ops designed around NVG.

## 2. Weapon Sandbox (`data/weapons/*.tres`)

| Slot | Weapon | Category | Damage | HS Mult | Mag / Reserve | ROF | Reload | Pellets | Hip / ADS Spread | ADS FOV |
|---|---|---|---|---|---|---|---|---|---|---|
| `1` | M4A1 Carbine | Assault Rifle | 28 | 2.5× | 30 / 150 | 0.10s (Auto) | 1.65s | 1 | 1.6° / 0.25° | 54° |
| `2` | M9 Tactical | Sidearm | 24 | 2.5× | 12 / 72 | 0.18s (Semi) | 1.15s | 1 | 1.8° / 0.35° | 62° |
| `3` | M870 Breacher | Shotgun | 16 | 1.8× | 6 / 30 | 0.72s (Pump) | 1.95s | 8 | 5.2° / 3.4° | 60° |

## 3. Player Kit
- **Movement:** Walk `5.2 m/s`, Sprint `8.2 m/s`, Crouch `2.8 m/s`, Crouch-Slide burst `10.6 m/s` (`0.55s`), Jump `5.2 m/s`.
- **Survivability:** `100 HP`, `4.5s` regen delay after taking damage, `22 HP/s` recovery.
- **Tactical Gear:** `3` Frag Grenades (`G`, max `5`, `8.5m` LOS radial blast up to `165` dmg), Quick Melee (`V`, `75` dmg), Night Vision Goggles (`N`).

## 4. Enemy Archetypes (`scripts/ai/enemy_soldier.gd`)

| Archetype | Base HP (Regular) | Move Speed | Burst | Damage/Shot | Visual / Notes |
|---|---|---|---|---|---|
| `RIFLEMAN` | 90 | 3.8 m/s | 3 | 8 | Holds mid-range cover & strafes |
| `RUSHER` | 75 | 5.1 m/s | 4 | 7 | Warm tactical tint, closes distance aggressively |
| `COMMANDER` | 320 | 3.2 m/s | 5 | 10 | `1.12×` scale, dark gunmetal tint, triggers HUD Boss HP Bar |

Difficulty scaling (`SettingsManager.difficulty`):
- **Recruit:** Enemy damage `0.65×`, Enemy HP `0.80×`
- **Regular:** Enemy damage `1.00×`, Enemy HP `1.00×`
- **Veteran:** Enemy damage `1.45×`, Enemy HP `1.25×`

## 5. Mission Pacing
1. **Operation Daybreak (Daylight):** Clear 5-man outer checkpoint → Destroy Comms Relay (shoot or hold-E) → Repel 5-man north alley wave → Extract.
2. **Operation Ironclad (Dusk):** Breach yard & hack Intel A → Push warehouse & hack Intel B (+ 3 flanking Rushers) → Defeat Ironclad Commander + 2 escorts → Extract.
3. **Operation Blackout (Night Ops):** Plant C4 on Radar Alpha (`1.8s` hold + `2.8s` countdown) → Plant C4 on Radar Bravo → Move to elevated Helipad → Defend for `45s` against escalating rush wave and Night Commander.
