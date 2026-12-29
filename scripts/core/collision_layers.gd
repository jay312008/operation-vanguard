extends Node
## Centralized 3D physics collision layer bitmasks for Operation Vanguard.

const WORLD: int = 1        # Layer 1
const PLAYER: int = 2       # Layer 2
const ENEMY: int = 4        # Layer 3
const HITBOX: int = 8       # Layer 4
const INTERACTABLE: int = 16 # Layer 5
const PROJECTILE: int = 32  # Layer 6

const HITSCAN_MASK: int = WORLD | HITBOX
const ENEMY_LOS_MASK: int = WORLD | PLAYER
const ENEMY_HIT_PLAYER_MASK: int = WORLD | PLAYER
const INTERACT_MASK: int = INTERACTABLE
const EXPLOSION_LOS_MASK: int = WORLD
const WORLD_AND_ENEMY: int = WORLD | ENEMY
const WORLD_AND_PLAYER: int = WORLD | PLAYER
