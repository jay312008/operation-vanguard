class_name WeaponData
extends Resource
## Data-driven definition for a playable weapon in Operation Vanguard.

@export var weapon_id: String = ""
@export var display_name: String = ""
@export var slot_index: int = 0
@export var category: String = "ASSAULT RIFLE"
@export var damage: float = 28.0
@export var headshot_multiplier: float = 2.5
@export var fire_rate: float = 0.10
@export var is_automatic: bool = true
@export var magazine_size: int = 30
@export var reserve_ammo: int = 150
@export var reload_time: float = 1.65
@export var pellets: int = 1
@export var hip_spread_deg: float = 1.6
@export var ads_spread_deg: float = 0.25
@export var recoil_pitch: float = 1.15
@export var recoil_yaw: float = 0.42
@export var ads_fov: float = 54.0
@export var shot_range: float = 120.0
@export var hip_position: Vector3 = Vector3(0.24, -0.26, -0.52)
@export var ads_position: Vector3 = Vector3(0.0, -0.17, -0.38)
@export var fire_sfx_key: String = "rifle_segments"
@export var model_path: String = ""
@export var albedo_path: String = ""
@export var fire_anim_fbx: String = ""
@export var reload_anim_fbx: String = ""
@export var base_pose_fbx: String = ""
@export var arms_base_fbx: String = ""
@export var arms_fire_fbx: String = ""
@export var arms_reload_fbx: String = ""
@export var arms_draw_fbx: String = ""
