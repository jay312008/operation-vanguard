class_name MissionData
extends Resource
## Campaign mission metadata used by GameManager and Main Menu mission cards.

@export var mission_id: String = ""
@export var codename: String = ""
@export var location: String = ""
@export var time_of_day: String = ""
@export_multiline var briefing: String = ""
@export var scene_path: String = ""
@export var par_time_sec: float = 180.0
