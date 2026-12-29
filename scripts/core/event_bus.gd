extends Node
## Decoupled global event bus connecting gameplay, AI, objectives, audio, and UI.

signal player_health_changed(current: float, max_hp: float)
signal player_damaged_from(source_pos: Vector3, amount: float)
signal player_stance_changed(stance_name: String)
signal player_downed()
signal player_revived()
signal player_died()
signal revive_progress_changed(visible: bool, text: String, progress: float)
signal killstreak_banner(title: String, subtitle: String, color: Color)

signal weapon_equipped(weapon_data: Resource, slot_index: int)
signal ammo_updated(mag: int, reserve: int, weapon_name: String)
signal reloading_state_changed(is_reloading: bool, duration: float)
signal grenade_count_changed(count: int)
signal crosshair_spread_changed(spread_px: float, is_ads: bool)

signal hit_confirmed(is_headshot: bool, is_kill: bool, damage: float)
signal enemy_killed(enemy_name: String, is_headshot: bool, position: Vector3)

signal objective_updated(title: String, subtitle: String, progress_text: String, world_target: Vector3, has_target: bool)
signal radio_message(callsign: String, text: String, duration: float)
signal interact_prompt_changed(visible: bool, text: String, progress: float)
signal extraction_timer_updated(active: bool, seconds_left: float)
signal nvg_toggled(enabled: bool)
signal boss_health_changed(visible: bool, boss_name: String, current: float, max_hp: float)

signal mission_completed(stats: Dictionary)
signal mission_failed(reason: String)
