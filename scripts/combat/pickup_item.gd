class_name PickupItem
extends Area3D
## Tactical resupply pickup (ammo refill, grenade, and medkit heal).

@export var ammo_multiplier: float = 1.0
@export var heal_amount: float = 35.0
@export var grenade_amount: int = 1
@export var prompt_text: String = "[E] RESUPPLY (AMMO + MED + FRAG)"

var _collected: bool = false
var _bob_t: float = 0.0
var _base_y: float = 0.0


func _ready() -> void:
	collision_layer = CollisionLayers.INTERACTABLE
	collision_mask = CollisionLayers.PLAYER
	monitoring = true
	monitorable = true
	_base_y = position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _collected:
		return
	_bob_t += delta
	rotate_y(delta * 1.1)
	position.y = _base_y + sin(_bob_t * 2.4) * 0.06


func _on_body_entered(body: Node) -> void:
	if _collected or not body.is_in_group("player"):
		return
	interact(body)


func get_interact_prompt() -> String:
	return prompt_text


func is_hold_interact() -> bool:
	return false


func interact(player: Node) -> void:
	if _collected:
		return
	_collected = true
	if player.has_method("resupply"):
		player.resupply(ammo_multiplier, heal_amount, grenade_amount)
	AudioManager.play_ui("change_weapon", -1.5, 0.05)
	EventBus.radio_message.emit("SUPPLY", "AMMO, MEDKIT & FRAG RESUPPLIED", 2.0)
	queue_free()
