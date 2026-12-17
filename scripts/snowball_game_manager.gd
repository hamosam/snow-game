extends Node

const SANTA_SCENE := preload("res://scenes/santa_enemy.tscn")
const TOUCH_CONTROLS_SCRIPT := preload("res://scripts/touch_controls.gd")
const GIFT_SCRIPT := preload("res://scripts/gift_pickup.gd")
const SNOWFALL_SCRIPT := preload("res://scripts/snowfall_fx.gd")
const REMOTE_PLAYER_SCRIPT := preload("res://scripts/remote_player.gd")
const SNOWBALL_SCRIPT := preload("res://scripts/snowball.gd")
const NETWORK_SCRIPT := preload("res://scripts/network_manager.gd")
const LOBBY_BG_TEX := preload("res://assets/ui/lobby_bg.jpg")

const TOTAL_CAMPAIGN_ROUNDS: int = 5
const HOST_CREATE_PASSWORD: String = "hamosamsnow"
const GAME_VERSION: String = "v1.2"

const PVP_SPAWN_POINTS: Array[Vector3] = [
	Vector3(0.0, 0.85, 14.5),
	Vector3(0.0, 0.85, -14.5),
	Vector3(-11.0, 0.85, 0.0),
	Vector3(11.0, 0.85, 0.0),
	Vector3(-9.0, 0.85, -11.5),
	Vector3(9.0, 0.85, 11.5),
]

const ARENA_SPAWN_POINTS: Array[Vector3] = [
	Vector3(-8.5, 0.8, -14.0),
	Vector3(0.0, 0.8, -15.0),
	Vector3(8.5, 0.8, -14.0),
	Vector3(-11.0, 0.8, -4.5),
	Vector3(11.0, 0.8, -4.5),
	Vector3(-9.5, 0.8, 5.0),
	Vector3(9.5, 0.8, 5.0),
	Vector3(0.0, 0.8, -2.5),
]

const RIM_SPAWN_POINTS: Array[Vector3] = [
	Vector3(-18.5, 3.0, -4.0),
	Vector3(18.5, 3.0, -4.0),
	Vector3(-18.5, 3.0, 2.5),
	Vector3(18.5, 3.0, 2.5),
	Vector3(-6.0, 3.0, -20.5),
	Vector3(6.0, 3.0, -20.5),
]

const UPGRADE_POOL: Array[Dictionary] = [
	{"id": "frost", "title": "빙결 눈덩이", "desc": "모든 눈덩이가 적을 얼려\n이동과 투척을 둔화시킵니다", "color": Color(0.25, 0.78, 1.0)},
	{"id": "multishot", "title": "멀티 스노우볼", "desc": "한 번에 던지는 눈덩이 +1발\n(최대 3발 부채꼴 투척)", "color": Color(0.98, 0.76, 0.24)},
	{"id": "splash", "title": "폭발 강구", "desc": "차징 투척 시 착탄 주변\n산타들에게 범위 피해!", "color": Color(1.0, 0.45, 0.35)},
	{"id": "rapid", "title": "초고속 투척", "desc": "차징 속도와 연사 속도\n+28% 빨라집니다", "color": Color(0.45, 0.92, 0.55)},
	{"id": "power", "title": "강력 눈덩이", "desc": "눈덩이 및 빙결폭탄 피해량\n+28% 증가합니다", "color": Color(0.95, 0.55, 0.88)},
	{"id": "vitality", "title": "겨울 체력 강화", "desc": "최대 HP +30 증가\n및 즉시 체력 50 회복", "color": Color(0.32, 0.86, 0.68)},
	{"id": "agility", "title": "민첩 스케이트", "desc": "이동 속도 +16%\n빙결폭탄 쿨타임 18% 단축", "color": Color(0.55, 0.74, 1.0)},
]

@export var player_path: NodePath = NodePath("../Player")
@export var sun_path: NodePath = NodePath("../Sun")
@export var env_path: NodePath = NodePath("../WorldEnvironment")

var player: CharacterBody3D
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var enemies_container: Node3D
var remotes_container: Node3D
var pickups_container: Node3D
var snowfall: MultiMeshInstance3D
var net: Node

var is_pvp_mode: bool = false
var _in_lobby: bool = true
var _remote_avatars: Dictionary = {}  # peer_id -> CharacterBody3D
var _net_send_timer: float = 0.0
var _net_idle_timer: float = 0.0
var _last_sent_pos: Vector3 = Vector3(9999.0, 9999.0, 9999.0)
var _last_sent_yaw: float = 9999.0
var _last_sent_crouch: bool = false
var _last_sent_hp: float = -1.0
var _pvp_respawn_timer: float = 0.0
var _pvp_respawn_last_sec: int = -1
var _banner_tween: Tween

var current_round: int = 0
var score: int = 0
var total_kills: int = 0
var total_headshots: int = 0
var shots_fired: int = 0
var shots_hit: int = 0
var combo_count: int = 0
var combo_timer: float = 0.0
var endless_mode: bool = false
var touch_ui_enabled: bool = false

var _active_enemies: Array[Node3D] = []
var _round_transitioning: bool = false
var _choosing_upgrade: bool = false
var _game_ended: bool = false

# HUD elements
var _hud: CanvasLayer
var _touch_controls: Control
var _round_label: Label
var _enemies_label: Label
var _score_label: Label
var _combo_label: Label
var _buff_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _special_label: Label
var _charge_bar: ProgressBar
var _crosshair_root: Control
var _hitmarker: Label
var _hitmarker_timer: float = 0.0
var _headshot_popup: Label
var _headshot_timer: float = 0.0
var _banner_panel: PanelContainer
var _banner_label: Label
var _banner_sub_label: Label
var _damage_vignette: ColorRect
var _damage_flash_alpha: float = 0.0
var _mouse_prompt: Label
var _touch_toggle_btn: Button
var _upgrade_overlay: ColorRect
var _upgrade_cards_box: HBoxContainer
var _overlay_panel: ColorRect
var _overlay_title: Label
var _overlay_stats: Label
var _restart_btn: Button
var _continue_btn: Button
var _lobby_btn: Button
var _hint_panel: PanelContainer
var _top_card: PanelContainer
var _bottom_box: VBoxContainer
var _kill_log_box: VBoxContainer
var _hud_visible: bool = true

# Lobby UI
var _lobby_overlay: ColorRect
var _lobby_menu_box: VBoxContainer
var _lobby_room_box: VBoxContainer
var _nick_input: LineEdit
var _code_input: LineEdit
var _host_pw_box: HBoxContainer
var _host_pw_input: LineEdit
var _room_code_label: Label
var _room_status_label: Label
var _room_players_label: Label
var _host_start_btn: Button
var _lobby_status_label: Label


func _ready() -> void:
	player = get_node_or_null(player_path) as CharacterBody3D
	sun = get_node_or_null(sun_path) as DirectionalLight3D
	world_env = get_node_or_null(env_path) as WorldEnvironment

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	get_parent().call_deferred("add_child", enemies_container)

	remotes_container = Node3D.new()
	remotes_container.name = "RemotePlayers"
	get_parent().call_deferred("add_child", remotes_container)

	pickups_container = Node3D.new()
	pickups_container.name = "Pickups"
	get_parent().call_deferred("add_child", pickups_container)

	snowfall = SNOWFALL_SCRIPT.new() as MultiMeshInstance3D
	snowfall.name = "SnowfallFX"
	snowfall.target = player
	get_parent().call_deferred("add_child", snowfall)

	net = NETWORK_SCRIPT.new()
	net.name = "NetworkManager"
	add_child(net)
	net.status_changed.connect(_on_net_status_changed)
	net.room_ready.connect(_on_net_room_ready)
	net.roster_updated.connect(_on_net_roster_updated)
	net.match_started.connect(_on_pvp_match_started)
	net.round_started.connect(_on_pvp_round_started)
	net.round_ended.connect(_on_pvp_round_ended)
	net.remote_state_received.connect(_on_remote_state_received)
	net.remote_throw_received.connect(_on_remote_throw_received)
	net.remote_hit_received.connect(_on_remote_hit_received)
	net.player_eliminated_received.connect(_on_player_eliminated_received)
	net.player_respawned_received.connect(_on_player_respawned_received)
	net.round_timer_updated.connect(_on_pvp_round_timer_updated)
	net.connection_lost.connect(_on_net_connection_lost)

	touch_ui_enabled = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()
	_build_hud()
	_build_lobby_ui()

	if player:
		player.hp_changed.connect(_on_player_hp_changed)
		player.player_died.connect(_on_player_died)
		player.player_died_from.connect(_on_player_died_from)
		player.snowball_thrown.connect(_on_snowball_thrown)
		player.hit_confirmed.connect(_on_hit_confirmed)
		player.pvp_snowball_fired.connect(_on_pvp_snowball_fired)
		player.pvp_hit_landed.connect(_on_pvp_hit_landed)
		player.charge_changed.connect(_on_charge_changed)
		player.damage_taken.connect(_on_damage_taken)
		player.mouse_capture_changed.connect(_on_mouse_capture_changed)
		player.special_cooldown_updated.connect(_on_special_cooldown_updated)
		player.buff_status_changed.connect(_on_buff_status_changed)
		_on_player_hp_changed(player.hp, player.max_hp)

	call_deferred("_enter_lobby")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		if not touch_ui_enabled and not _in_lobby and not _game_ended and not _choosing_upgrade:
			_apply_touch_mode(true)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H:
			_hud_visible = not _hud_visible
			if _hint_panel:
				_hint_panel.visible = _hud_visible and not touch_ui_enabled
		elif event.keycode == KEY_T:
			_apply_touch_mode(not touch_ui_enabled)
		elif event.keycode == KEY_R and _game_ended and not _in_lobby:
			if is_pvp_mode:
				if net and net.is_host:
					net.host_start_match()
			else:
				_start_new_game()


func _process(delta: float) -> void:
	# Sync touch joystick into player
	if player and _touch_controls and _touch_controls.visible:
		player.touch_move_vec = _touch_controls.move_vector
		player.touch_sprint = _touch_controls.sprint_active
	elif player:
		player.touch_move_vec = Vector2.ZERO
		player.touch_sprint = false

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and _hitmarker:
			_hitmarker.visible = false

	if _headshot_timer > 0.0:
		_headshot_timer -= delta
		if _headshot_timer <= 0.0 and _headshot_popup:
			_headshot_popup.visible = false

	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_count = 0
			_update_combo_ui()

	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 2.2)
		if _damage_vignette:
			_damage_vignette.color = Color(0.75, 0.14, 0.2, _damage_flash_alpha * 0.45)

	# Send local player transform to PvP peers at adaptive rate (only while alive)
	if is_pvp_mode and not _in_lobby and not _game_ended and player:
		if net and net.is_connected_to_room and net.match_active and player.combat_enabled and player.hp > 0.0:
			var p_count: int = net.players.size()
			var send_interval: float = 0.055 if p_count <= 6 else (0.10 if p_count <= 14 else 0.15)
			_net_send_timer += delta
			_net_idle_timer += delta
			if _net_send_timer >= send_interval:
				_net_send_timer = 0.0
				var moved: bool = player.global_position.distance_squared_to(_last_sent_pos) > 0.002
				var turned: bool = absf(angle_difference(player.rotation.y, _last_sent_yaw)) > 0.015
				var state_changed: bool = moved or turned or (player._is_crouching != _last_sent_crouch) or (absf(player.hp - _last_sent_hp) > 0.4)
				if state_changed or _net_idle_timer >= 0.45:
					_net_idle_timer = 0.0
					_last_sent_pos = player.global_position
					_last_sent_yaw = player.rotation.y
					_last_sent_crouch = player._is_crouching
					_last_sent_hp = player.hp
					net.send_my_state(player.global_position, player.rotation.y, player._is_crouching, player.hp)

		if _pvp_respawn_timer > 0.0:
			_pvp_respawn_timer -= delta
			var rem_sec: int = maxi(1, int(ceilf(_pvp_respawn_timer)))
			if rem_sec != _pvp_respawn_last_sec:
				_pvp_respawn_last_sec = rem_sec
				if _banner_panel and _banner_panel.visible and _banner_sub_label:
					_banner_sub_label.text = "%d초 후 다시 부활합니다..." % rem_sec
			if _pvp_respawn_timer <= 0.0:
				_pvp_respawn_timer = 0.0
				_pvp_respawn_last_sec = -1
				_do_pvp_respawn()


func _apply_touch_mode(enabled: bool) -> void:
	touch_ui_enabled = enabled
	var active_play: bool = not _in_lobby and not _choosing_upgrade and not _game_ended
	if _top_card:
		_top_card.visible = not _in_lobby
	if _bottom_box:
		_bottom_box.visible = not _in_lobby
	if _touch_toggle_btn:
		_touch_toggle_btn.visible = not _in_lobby
		_touch_toggle_btn.text = "태블릿 터치: ON (T)" if enabled else "태블릿 터치: OFF (T)"
	if _kill_log_box:
		_kill_log_box.visible = is_pvp_mode and not _in_lobby
	if _touch_controls:
		_touch_controls.visible = enabled and active_play
		if not enabled or not active_play:
			_touch_controls.reset_inputs()
	if _hint_panel:
		_hint_panel.visible = _hud_visible and not enabled and active_play
	if _special_label and _special_label.get_parent():
		_special_label.get_parent().visible = not enabled and active_play
	if player:
		player.set_touch_mode(enabled and active_play)
	if _crosshair_root:
		_crosshair_root.visible = (enabled or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and active_play
		_crosshair_root.scale = Vector2(1.32, 1.32) if enabled else Vector2.ONE
	if _mouse_prompt:
		_mouse_prompt.visible = (not enabled) and (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED) and active_play


func _start_new_game() -> void:
	is_pvp_mode = false
	_in_lobby = false
	if _lobby_overlay:
		_lobby_overlay.visible = false
	_clear_all_dynamic_nodes()
	current_round = 0
	score = 0
	total_kills = 0
	total_headshots = 0
	shots_fired = 0
	shots_hit = 0
	combo_count = 0
	combo_timer = 0.0
	endless_mode = false
	_game_ended = false
	_choosing_upgrade = false
	_round_transitioning = false

	if _overlay_panel:
		_overlay_panel.visible = false
	if _upgrade_overlay:
		_upgrade_overlay.visible = false
	if player:
		player.reset_for_new_game()
	if _touch_controls:
		_touch_controls.reset_inputs()
	_apply_touch_mode(touch_ui_enabled)

	_update_combo_ui()
	_update_top_hud()
	_begin_next_round()


func _continue_endless() -> void:
	endless_mode = true
	_game_ended = false
	if _overlay_panel:
		_overlay_panel.visible = false
	if player:
		player.combat_enabled = true
		player.heal_full()
	_apply_touch_mode(touch_ui_enabled)
	_begin_next_round()


func _begin_next_round() -> void:
	if _round_transitioning or _game_ended:
		return
	_round_transitioning = true
	current_round += 1
	_apply_round_atmosphere(current_round)

	var is_boss_round: bool = (current_round == TOTAL_CAMPAIGN_ROUNDS) or (current_round > TOTAL_CAMPAIGN_ROUNDS and current_round % 3 == 0)
	var title: String = "ROUND %d" % current_round
	var subtitle: String = "겨울 밤 보스전! 거대 산타 출현!" if is_boss_round else "머리 조준 시 헤드샷 2배 피해!"
	_show_banner(title, subtitle, 2.2)
	SnowSfx.play_2d(self, "round_start", -5.0)
	_update_top_hud()

	await get_tree().create_timer(1.5).timeout
	if _game_ended or not is_inside_tree():
		return

	_spawn_round_enemies(current_round, is_boss_round)
	_round_transitioning = false
	_update_top_hud()


func _apply_round_atmosphere(round_num: int) -> void:
	if snowfall:
		snowfall.set_intensity(clampf(float(round_num - 1) / 4.0, 0.15, 1.0))

	if world_env == null or world_env.environment == null:
		return
	var env: Environment = world_env.environment
	var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial if env.sky else null

	if round_num <= 2:
		# Crisp bright winter day
		if sky_mat:
			sky_mat.sky_top_color = Color(0.24, 0.48, 0.82)
			sky_mat.sky_horizon_color = Color(0.72, 0.84, 0.95)
		env.fog_light_color = Color(0.74, 0.84, 0.95)
		env.ambient_light_color = Color(0.68, 0.80, 0.94)
		env.ambient_light_energy = 0.45
		env.fog_density = 0.0045
		if sun:
			sun.light_color = Color(1.0, 0.96, 0.92)
			sun.light_energy = 0.72
	elif round_num <= 4:
		# Warm golden winter sunset
		if sky_mat:
			sky_mat.sky_top_color = Color(0.26, 0.34, 0.64)
			sky_mat.sky_horizon_color = Color(0.95, 0.68, 0.56)
		env.fog_light_color = Color(0.88, 0.70, 0.66)
		env.ambient_light_color = Color(0.86, 0.72, 0.72)
		env.ambient_light_energy = 0.48
		env.fog_density = 0.0055
		if sun:
			sun.light_color = Color(1.0, 0.78, 0.58)
			sun.light_energy = 0.78
	else:
		# Twilight blue winter blizzard night (Boss Round!)
		if sky_mat:
			sky_mat.sky_top_color = Color(0.06, 0.11, 0.26)
			sky_mat.sky_horizon_color = Color(0.24, 0.36, 0.56)
		env.fog_light_color = Color(0.25, 0.36, 0.55)
		env.ambient_light_color = Color(0.42, 0.58, 0.85)
		env.ambient_light_energy = 0.55
		env.fog_density = 0.0075
		if sun:
			sun.light_color = Color(0.72, 0.84, 1.0)
			sun.light_energy = 0.55


func _spawn_round_enemies(round_num: int, is_boss_round: bool) -> void:
	var roster: Array[String] = []
	if is_boss_round:
		roster.append("boss")
		roster.append("gold")
		roster.append("tank")
		roster.append("mini")
		roster.append("mini")
		var extra: int = mini(2 + int(round_num * 0.5), 6)
		for _i in range(extra):
			roster.append("normal")
	elif round_num == 1:
		roster = ["normal", "normal", "normal", "mini"]
	elif round_num == 2:
		roster = ["normal", "normal", "normal", "mini", "gold"]
	elif round_num == 3:
		roster = ["normal", "normal", "normal", "mini", "mini", "tank", "gold"]
	elif round_num == 4:
		roster = ["normal", "normal", "normal", "mini", "mini", "tank", "tank", "gold", "normal"]
	else:
		var total: int = mini(6 + round_num, 13)
		roster.append("gold")
		roster.append("tank")
		for i in range(total - 2):
			var roll: float = randf()
			if roll < 0.28:
				roster.append("mini")
			elif roll < 0.45:
				roster.append("tank")
			else:
				roster.append("normal")

	var pool: Array[Vector3] = []
	pool.append_array(ARENA_SPAWN_POINTS)
	if round_num >= 2:
		pool.append_array(RIM_SPAWN_POINTS)
	pool.shuffle()

	for v_name in roster:
		var sp: Vector3
		if v_name == "boss":
			sp = _pick_safe_spawn([Vector3(0.0, 0.85, -14.5), Vector3(0.0, 0.85, -8.0)], 10.0)
		else:
			sp = _pick_safe_spawn(pool, 10.5)
			sp.x += randf_range(-1.8, 1.8)
			sp.z += randf_range(-1.8, 1.8)
		_spawn_one_santa(sp, round_num, v_name)


func _pick_safe_spawn(pool: Array[Vector3], min_player_dist: float) -> Vector3:
	if pool.is_empty():
		return Vector3(0.0, 1.0, -14.0)
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3(0.0, 0.7, 15.0)
	var best: Vector3 = pool[0]
	var best_d: float = -1.0
	for _try in range(pool.size()):
		var cand: Vector3 = pool[randi() % pool.size()]
		var d: float = cand.distance_to(player_pos)
		if d >= min_player_dist:
			return cand
		if d > best_d:
			best_d = d
			best = cand
	return best


func _resolve_ground_pos(candidate: Vector3) -> Vector3:
	if player == null or not is_instance_valid(player):
		return candidate
	var space := player.get_world_3d().direct_space_state
	# Try candidate + small offsets to find clean walkable snow (avoiding trees/barriers > 3.1m)
	for attempt in range(6):
		var ox: float = 0.0 if attempt == 0 else randf_range(-2.2, 2.2)
		var oz: float = 0.0 if attempt == 0 else randf_range(-2.2, 2.2)
		var tx: float = clampf(candidate.x + ox, -19.5, 19.5)
		var tz: float = clampf(candidate.z + oz, -21.0, 18.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(tx, 18.0, tz), Vector3(tx, -5.0, tz))
		query.collide_with_bodies = true
		query.collide_with_areas = false
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", candidate)
			if hp.y >= 0.25 and hp.y <= 3.15:
				return Vector3(hp.x, hp.y + 0.18, hp.z)
	# Guaranteed safe fallback on open center-north snow floor
	return Vector3(clampf(candidate.x, -10.0, 10.0), 1.1, clampf(candidate.z, -14.0, 4.0))


func _spawn_one_santa(pos: Vector3, round_num: int, variant_name: String) -> void:
	var safe_pos: Vector3 = _resolve_ground_pos(pos)
	var santa: CharacterBody3D = SANTA_SCENE.instantiate() as CharacterBody3D
	enemies_container.add_child(santa)
	santa.global_position = safe_pos
	santa.configure(round_num, player, variant_name)
	santa.defeated.connect(_on_enemy_defeated)
	_active_enemies.append(santa)

	# Tween visual ModelPivot only — NEVER shrink CharacterBody3D's physics collider!
	var pivot: Node3D = santa.get_node_or_null("ModelPivot") as Node3D
	if pivot:
		pivot.scale = Vector3.ONE * 0.05
		var tween := santa.create_tween()
		tween.tween_property(pivot, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_gift_at(pos: Vector3, forced_kind: String = "") -> void:
	var kind: String = forced_kind
	if kind.is_empty():
		var r: float = randf()
		if r < 0.45:
			kind = "heal"
		elif r < 0.75:
			kind = "rapid"
		else:
			kind = "frost"
	var gift: Node3D = GIFT_SCRIPT.new()
	pickups_container.add_child(gift)
	gift.setup(pos + Vector3(0.0, 0.35, 0.0), kind, player)
	gift.collected.connect(_on_gift_collected)


func _on_gift_collected(kind: String) -> void:
	if player:
		player.apply_gift_buff(kind)
	var msg: String = "체력 +38 회복!"
	if kind == "rapid":
		msg = "선물 획득: 8초간 초고속 연사!"
	elif kind == "frost":
		msg = "선물 획득: 10초간 빙결 눈덩이!"
	_show_banner("선물 상자!", msg, 1.5)


func _on_enemy_defeated(enemy: Node3D, score_value: int, variant_name: String, death_pos: Vector3) -> void:
	_active_enemies.erase(enemy)
	total_kills += 1
	var combo_mult: float = 1.0 + minf(float(maxi(combo_count - 1, 0)) * 0.2, 2.0)
	score += int(roundf(float(score_value) * combo_mult))
	_update_top_hud()

	# Gift drops
	if variant_name == "gold":
		_spawn_gift_at(death_pos)
	elif variant_name == "boss":
		_spawn_gift_at(death_pos + Vector3(-1.2, 0.0, 0.0), "heal")
		_spawn_gift_at(death_pos + Vector3(1.2, 0.0, 0.0), "rapid")
	elif randf() < 0.25:
		_spawn_gift_at(death_pos)

	if _active_enemies.is_empty() and not _round_transitioning and not _game_ended:
		_on_round_cleared()


func _on_round_cleared() -> void:
	var bonus: int = current_round * 200
	score += bonus
	_update_top_hud()
	SnowSfx.play_2d(self, "round_clear", -4.0)

	if current_round == TOTAL_CAMPAIGN_ROUNDS and not endless_mode:
		_game_ended = true
		if player:
			player.combat_enabled = false
		if _touch_controls:
			_touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_on_mouse_capture_changed(false)
		_show_result_overlay(true)
		return

	_show_banner("ROUND %d 클리어!" % current_round, "보너스 +%d점  |  강화 카드를 선택하세요!" % bonus, 1.6)
	await get_tree().create_timer(1.4).timeout
	if not _game_ended and is_inside_tree():
		_open_upgrade_picker()


func _open_upgrade_picker() -> void:
	_choosing_upgrade = true
	if player:
		player.combat_enabled = false
		player.heal_amount(35.0)
	if _touch_controls:
		_touch_controls.reset_inputs()
		_touch_controls.visible = false
	if _crosshair_root:
		_crosshair_root.visible = false
	if _mouse_prompt:
		_mouse_prompt.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	for c in _upgrade_cards_box.get_children():
		c.queue_free()

	var candidates: Array[Dictionary] = []
	for u in UPGRADE_POOL:
		if u["id"] == "multishot" and player and player.multishot_level >= 2:
			continue
		candidates.append(u)
	candidates.shuffle()

	var picks: int = mini(3, candidates.size())
	for i in range(picks):
		var u: Dictionary = candidates[i]
		var card := _make_upgrade_card_button(u)
		_upgrade_cards_box.add_child(card)

	_upgrade_overlay.visible = true


func _make_upgrade_card_button(u: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(215, 220)
	var col: Color = u["color"]
	var normal_style := _make_glass_style(Color(0.08, 0.14, 0.24, 0.94), 16, 16, 18)
	normal_style.border_width_left = 2
	normal_style.border_width_top = 3
	normal_style.border_width_right = 2
	normal_style.border_width_bottom = 2
	normal_style.border_color = col
	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color(0.14, 0.22, 0.36, 0.98)
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 14
	vbox.offset_right = -14
	vbox.offset_top = 18
	vbox.offset_bottom = -18
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = str(u["title"])
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", col)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(u["desc"])
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 15)
	desc_lbl.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0, 0.95))
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(desc_lbl)

	var tap_lbl := Label.new()
	tap_lbl.text = "선택하기"
	tap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tap_lbl.add_theme_font_size_override("font_size", 14)
	tap_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72, 0.9))
	tap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(tap_lbl)

	var up_id: String = str(u["id"])
	btn.pressed.connect(func(): _on_upgrade_selected(up_id))
	return btn


func _on_upgrade_selected(upgrade_id: String) -> void:
	if not _choosing_upgrade:
		return
	_choosing_upgrade = false
	_upgrade_overlay.visible = false
	SnowSfx.play_2d(self, "upgrade", -4.5)
	if player:
		player.apply_upgrade(upgrade_id)
		player.combat_enabled = true
	_apply_touch_mode(touch_ui_enabled)
	_begin_next_round()


func _on_player_died() -> void:
	if is_pvp_mode:
		return
	if _game_ended:
		return
	_game_ended = true
	_choosing_upgrade = false
	if _upgrade_overlay:
		_upgrade_overlay.visible = false
	if _touch_controls:
		_touch_controls.visible = false
	SnowSfx.play_2d(self, "game_over", -4.0)
	_show_result_overlay(false)


func _on_player_died_from(attacker_id: String) -> void:
	if not is_pvp_mode or _game_ended:
		return
	if _touch_controls:
		_touch_controls.reset_inputs()
		_touch_controls.visible = false
	if _crosshair_root:
		_crosshair_root.visible = false
	_pvp_respawn_timer = 3.0
	_pvp_respawn_last_sec = 3
	_show_banner("쓰러졌습니다!", "3초 후 다시 부활합니다...", 2.6)
	SnowSfx.play_2d(self, "game_over", -6.0)
	if net:
		_add_kill_log(attacker_id, net.my_id)
		net.send_eliminated(attacker_id)


func _on_snowball_thrown() -> void:
	shots_fired += 1


func _on_hit_confirmed(killed: bool, headshot: bool) -> void:
	shots_hit += 1
	combo_count += 1
	combo_timer = 4.5
	if headshot:
		total_headshots += 1
		score += 50
		if _headshot_popup:
			_headshot_popup.visible = true
			_headshot_timer = 0.75
	_update_combo_ui()
	_update_top_hud()

	if _hitmarker:
		_hitmarker.visible = true
		var col := Color(1.0, 0.86, 0.22, 1.0) if (killed or headshot) else Color(1.0, 1.0, 1.0, 0.95)
		_hitmarker.add_theme_color_override("font_color", col)
		_hitmarker_timer = 0.24 if (killed or headshot) else 0.14


func _update_combo_ui() -> void:
	if _combo_label == null:
		return
	if combo_count >= 2:
		_combo_label.visible = true
		_combo_label.text = "%d COMBO!" % combo_count
	else:
		_combo_label.visible = false


func _on_charge_changed(ratio: float) -> void:
	if _charge_bar == null:
		return
	_charge_bar.visible = ratio > 0.02
	_charge_bar.value = ratio * 100.0
	var fill_style := _charge_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill_style:
		fill_style.bg_color = Color(1.0, 0.84, 0.28, 0.95) if ratio >= 0.95 else Color(0.45, 0.84, 1.0, 0.95)


func _on_special_cooldown_updated(remaining: float, total: float) -> void:
	if _touch_controls:
		_touch_controls.set_special_cooldown(remaining, total)
	if _special_label:
		if remaining <= 0.01:
			_special_label.text = "빙결폭탄 READY (우클릭)"
			_special_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))
		else:
			_special_label.text = "빙결폭탄 %.1fs" % remaining
			_special_label.add_theme_color_override("font_color", Color(0.7, 0.78, 0.86, 0.85))


func _on_buff_status_changed(text: String) -> void:
	if _buff_label:
		_buff_label.visible = not text.is_empty()
		_buff_label.text = text


func _on_damage_taken(_amount: float) -> void:
	_damage_flash_alpha = 1.0


func _on_player_hp_changed(cur_hp: float, max_hp_val: float) -> void:
	if _hp_bar:
		_hp_bar.max_value = max_hp_val
		_hp_bar.value = cur_hp
		var fill := _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill:
			var r: float = cur_hp / maxf(max_hp_val, 1.0)
			if r > 0.55:
				fill.bg_color = Color(0.25, 0.82, 0.96, 1.0)
			elif r > 0.28:
				fill.bg_color = Color(0.98, 0.72, 0.22, 1.0)
			else:
				fill.bg_color = Color(0.94, 0.26, 0.28, 1.0)
	if _hp_label:
		_hp_label.text = "HP  %d / %d" % [int(ceilf(cur_hp)), int(max_hp_val)]


func _on_mouse_capture_changed(captured: bool) -> void:
	var active_play: bool = not _in_lobby and not _game_ended and not _choosing_upgrade
	if _crosshair_root:
		_crosshair_root.visible = (captured or touch_ui_enabled) and active_play
	if _mouse_prompt:
		_mouse_prompt.visible = (not captured) and (not touch_ui_enabled) and active_play


func _update_top_hud() -> void:
	if is_pvp_mode and net:
		var my_info: Dictionary = net.players.get(net.my_id, {})
		var my_wins: int = int(my_info.get("wins", 0))
		var my_rk: int = int(my_info.get("round_kills", 0))
		if _round_label:
			_round_label.text = "PVP R%d  |  %d초" % [maxi(net.current_pvp_round, 1), int(ceilf(net.round_time_left))]
		if _enemies_label:
			_enemies_label.text = "이번 라운드 %d킬 (목표 %d)" % [my_rk, net.KILLS_TO_WIN_ROUND]
		if _score_label:
			_score_label.text = "내 승리 %d / %d" % [my_wins, net.WINS_TO_CHAMPION]
		return

	if _round_label:
		if endless_mode or current_round > TOTAL_CAMPAIGN_ROUNDS:
			_round_label.text = "ROUND %d  (무한)" % maxi(current_round, 1)
		else:
			_round_label.text = "ROUND %d / %d" % [maxi(current_round, 1), TOTAL_CAMPAIGN_ROUNDS]
	if _enemies_label:
		_enemies_label.text = "남은 산타  %d" % _active_enemies.size()
	if _score_label:
		_score_label.text = "SCORE  %d" % score


func _show_banner(title: String, subtitle: String, duration: float) -> void:
	if _banner_panel == null:
		return
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_label.text = title
	_banner_sub_label.text = subtitle
	_banner_panel.visible = true
	_banner_panel.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.22)
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.35)
	_banner_tween.tween_callback(func(): _banner_panel.visible = false)


func _show_result_overlay(victory: bool) -> void:
	var acc: int = int(roundf((float(shots_hit) / float(maxi(shots_fired, 1))) * 100.0))
	_overlay_title.text = "눈싸움 우승!" if victory else "눈싸움 패배..."
	_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.38, 1.0) if victory else Color(1.0, 0.45, 0.45, 1.0))
	_overlay_stats.text = "도달 라운드: ROUND %d\n최종 점수: %d점\n처치한 산타: %d명 (헤드샷 %d회)\n명중률: %d%% (%d / %d)" % [
		current_round, score, total_kills, total_headshots, acc, shots_hit, shots_fired
	]
	if _restart_btn:
		_restart_btn.visible = true
	_continue_btn.visible = victory
	_overlay_panel.visible = true


func _clear_all_dynamic_nodes() -> void:
	for e in _active_enemies:
		if is_instance_valid(e):
			e.queue_free()
	_active_enemies.clear()
	if is_instance_valid(enemies_container):
		for c in enemies_container.get_children():
			c.queue_free()
	if is_instance_valid(remotes_container):
		for c in remotes_container.get_children():
			c.queue_free()
	_remote_avatars.clear()
	if is_instance_valid(pickups_container):
		for c in pickups_container.get_children():
			c.queue_free()
	if is_instance_valid(_kill_log_box):
		for c in _kill_log_box.get_children():
			c.queue_free()
	var root := get_tree().current_scene
	if root:
		for child in root.get_children():
			if child.name.begins_with("PlayerSnowball") or child.name.begins_with("EnemySnowball") or child.name.begins_with("SnowBurst") or child.name.begins_with("SnowTrailDot"):
				child.queue_free()


func _make_glass_style(bg: Color, radius: int = 10, pad_x: int = 14, pad_y: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = Color(0.75, 0.9, 1.0, 0.25)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "GameHUD"
	add_child(_hud)

	# Fullscreen damage flash vignette
	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.color = Color(0.75, 0.14, 0.2, 0.0)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_damage_vignette)

	# Tablet Dual-Thumb Touch Controls overlay
	_touch_controls = TOUCH_CONTROLS_SCRIPT.new() as Control
	_touch_controls.name = "TouchControls"
	_touch_controls.visible = touch_ui_enabled
	_touch_controls.look_dragged.connect(func(d: Vector2):
		if player:
			player.apply_touch_look(d)
	)
	_touch_controls.throw_state_changed.connect(func(held: bool):
		if player:
			player.set_touch_throw_held(held)
	)
	_touch_controls.jump_pressed.connect(func():
		if player:
			player.trigger_touch_jump()
	)
	_touch_controls.crouch_toggled.connect(func(active: bool):
		if player:
			player.touch_crouch = active
	)
	_touch_controls.special_pressed.connect(func():
		if player:
			player.trigger_special()
	)
	_hud.add_child(_touch_controls)

	# Top-left status card
	_top_card = PanelContainer.new()
	_top_card.position = Vector2(18, 18)
	_top_card.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.11, 0.18, 0.72), 12, 16, 12))
	_top_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_top_card)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 4)
	_top_card.add_child(top_vbox)

	_round_label = Label.new()
	_round_label.text = "ROUND 1 / 5"
	_round_label.add_theme_font_size_override("font_size", 22)
	_round_label.add_theme_color_override("font_color", Color(0.68, 0.92, 1.0, 1.0))
	top_vbox.add_child(_round_label)

	_enemies_label = Label.new()
	_enemies_label.text = "남은 산타  0"
	_enemies_label.add_theme_font_size_override("font_size", 16)
	_enemies_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85, 0.95))
	top_vbox.add_child(_enemies_label)

	_score_label = Label.new()
	_score_label.text = "SCORE  0"
	_score_label.add_theme_font_size_override("font_size", 15)
	_score_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65, 0.95))
	top_vbox.add_child(_score_label)

	_combo_label = Label.new()
	_combo_label.visible = false
	_combo_label.add_theme_font_size_override("font_size", 17)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25, 1.0))
	top_vbox.add_child(_combo_label)

	_buff_label = Label.new()
	_buff_label.visible = false
	_buff_label.add_theme_font_size_override("font_size", 14)
	_buff_label.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0, 1.0))
	top_vbox.add_child(_buff_label)

	# Top-right Tablet Mode Toggle Button
	_touch_toggle_btn = Button.new()
	_touch_toggle_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_touch_toggle_btn.offset_left = -195
	_touch_toggle_btn.offset_right = -18
	_touch_toggle_btn.offset_top = 18
	_touch_toggle_btn.offset_bottom = 54
	_touch_toggle_btn.add_theme_stylebox_override("normal", _make_glass_style(Color(0.08, 0.15, 0.26, 0.78), 10, 10, 6))
	_touch_toggle_btn.add_theme_font_size_override("font_size", 13)
	_touch_toggle_btn.focus_mode = Control.FOCUS_NONE
	_touch_toggle_btn.pressed.connect(func(): _apply_touch_mode(not touch_ui_enabled))
	_hud.add_child(_touch_toggle_btn)

	# Top-right PvP Kill Log (below touch toggle button, non-blocking)
	_kill_log_box = VBoxContainer.new()
	_kill_log_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_kill_log_box.offset_left = -310
	_kill_log_box.offset_right = -18
	_kill_log_box.offset_top = 64
	_kill_log_box.offset_bottom = 260
	_kill_log_box.add_theme_constant_override("separation", 6)
	_kill_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_log_box.visible = false
	_hud.add_child(_kill_log_box)

	# Center crosshair + hitmarker + headshot + charge bar
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_crosshair_root)

	var dot_bg := ColorRect.new()
	dot_bg.color = Color(0.04, 0.08, 0.14, 0.8)
	dot_bg.position = Vector2(-3, -3)
	dot_bg.size = Vector2(6, 6)
	dot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(dot_bg)

	var dot := ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 0.96)
	dot.position = Vector2(-2, -2)
	dot.size = Vector2(4, 4)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(dot)

	for rect_def in [
		[Vector2(-13, -1), Vector2(7, 2)],
		[Vector2(6, -1), Vector2(7, 2)],
		[Vector2(-1, -13), Vector2(2, 7)],
		[Vector2(-1, 6), Vector2(2, 7)],
	]:
		var shadow := ColorRect.new()
		shadow.color = Color(0.04, 0.08, 0.14, 0.72)
		shadow.position = rect_def[0] - Vector2(1, 1)
		shadow.size = rect_def[1] + Vector2(2, 2)
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(shadow)

		var tick := ColorRect.new()
		tick.color = Color(1.0, 1.0, 1.0, 0.92)
		tick.position = rect_def[0]
		tick.size = rect_def[1]
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(tick)

	_hitmarker = Label.new()
	_hitmarker.text = "×"
	_hitmarker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hitmarker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hitmarker.position = Vector2(-18, -22)
	_hitmarker.size = Vector2(36, 40)
	_hitmarker.add_theme_font_size_override("font_size", 28)
	_hitmarker.visible = false
	_hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_hitmarker)

	_headshot_popup = Label.new()
	_headshot_popup.text = "HEADSHOT! ×2"
	_headshot_popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headshot_popup.position = Vector2(-85, -52)
	_headshot_popup.size = Vector2(170, 28)
	_headshot_popup.add_theme_font_size_override("font_size", 18)
	_headshot_popup.add_theme_color_override("font_color", Color(1.0, 0.88, 0.24, 1.0))
	_headshot_popup.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.02, 0.9))
	_headshot_popup.add_theme_constant_override("outline_size", 4)
	_headshot_popup.visible = false
	_headshot_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_headshot_popup)

	_charge_bar = ProgressBar.new()
	_charge_bar.position = Vector2(-42, 22)
	_charge_bar.size = Vector2(84, 8)
	_charge_bar.show_percentage = false
	_charge_bar.visible = false
	_charge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cb_bg := StyleBoxFlat.new()
	cb_bg.bg_color = Color(0.05, 0.08, 0.14, 0.72)
	cb_bg.corner_radius_top_left = 4
	cb_bg.corner_radius_top_right = 4
	cb_bg.corner_radius_bottom_left = 4
	cb_bg.corner_radius_bottom_right = 4
	var cb_fill := StyleBoxFlat.new()
	cb_fill.bg_color = Color(0.45, 0.84, 1.0, 0.95)
	cb_fill.corner_radius_top_left = 4
	cb_fill.corner_radius_top_right = 4
	cb_fill.corner_radius_bottom_left = 4
	cb_fill.corner_radius_bottom_right = 4
	_charge_bar.add_theme_stylebox_override("background", cb_bg)
	_charge_bar.add_theme_stylebox_override("fill", cb_fill)
	_crosshair_root.add_child(_charge_bar)

	# Bottom-center HP + Special status (stays clear of left joystick & right touch buttons!)
	_bottom_box = VBoxContainer.new()
	_bottom_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bottom_box.offset_left = -310
	_bottom_box.offset_right = 310
	_bottom_box.offset_bottom = -16
	_bottom_box.offset_top = -102
	_bottom_box.alignment = BoxContainer.ALIGNMENT_END
	_bottom_box.add_theme_constant_override("separation", 6)
	_bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_bottom_box)

	var status_row := HBoxContainer.new()
	status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	status_row.add_theme_constant_override("separation", 10)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_box.add_child(status_row)

	var hp_panel := PanelContainer.new()
	hp_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.11, 0.18, 0.74), 10, 12, 8))
	hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(hp_panel)

	var hp_hbox := HBoxContainer.new()
	hp_hbox.add_theme_constant_override("separation", 10)
	hp_panel.add_child(hp_hbox)

	_hp_label = Label.new()
	_hp_label.text = "HP  100 / 100"
	_hp_label.custom_minimum_size = Vector2(100, 0)
	_hp_label.add_theme_font_size_override("font_size", 14)
	_hp_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0, 1.0))
	hp_hbox.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(145, 16)
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hp_bar.show_percentage = false
	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color(0.05, 0.08, 0.12, 0.85)
	hp_bg.corner_radius_top_left = 5
	hp_bg.corner_radius_top_right = 5
	hp_bg.corner_radius_bottom_left = 5
	hp_bg.corner_radius_bottom_right = 5
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.25, 0.82, 0.96, 1.0)
	hp_fill.corner_radius_top_left = 5
	hp_fill.corner_radius_top_right = 5
	hp_fill.corner_radius_bottom_left = 5
	hp_fill.corner_radius_bottom_right = 5
	_hp_bar.add_theme_stylebox_override("background", hp_bg)
	_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_hbox.add_child(_hp_bar)

	var sp_panel := PanelContainer.new()
	sp_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.11, 0.18, 0.74), 10, 12, 8))
	sp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(sp_panel)

	_special_label = Label.new()
	_special_label.text = "빙결폭탄 READY (우클릭)"
	_special_label.add_theme_font_size_override("font_size", 14)
	_special_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))
	sp_panel.add_child(_special_label)

	_hint_panel = PanelContainer.new()
	_hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.10, 0.16, 0.58), 8, 12, 6))
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_box.add_child(_hint_panel)

	var hint_lbl := Label.new()
	hint_lbl.text = "좌클릭(꾹) 투척 | 우클릭 빙결폭탄 | WASD 이동 | Shift 달리기 | Space 점프 | Ctrl 엄폐 | T 태블릿UI"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0, 0.92))
	_hint_panel.add_child(hint_lbl)

	# Top-center round banner
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_panel.offset_top = 66
	_banner_panel.offset_left = -250
	_banner_panel.offset_right = 250
	_banner_panel.offset_bottom = 148
	_banner_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.12, 0.22, 0.84), 14, 22, 12))
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_banner_panel)

	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(bv)

	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 28)
	_banner_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	bv.add_child(_banner_label)

	_banner_sub_label = Label.new()
	_banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub_label.add_theme_font_size_override("font_size", 14)
	_banner_sub_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 0.95))
	bv.add_child(_banner_sub_label)

	# Mouse unlock hint
	_mouse_prompt = Label.new()
	_mouse_prompt.text = "화면을 클릭하면 눈싸움 시점 조작을 계속합니다"
	_mouse_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mouse_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mouse_prompt.offset_top = 20
	_mouse_prompt.offset_left = -220
	_mouse_prompt.offset_right = 220
	_mouse_prompt.offset_bottom = 48
	_mouse_prompt.add_theme_font_size_override("font_size", 15)
	_mouse_prompt.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.95))
	_mouse_prompt.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.85))
	_mouse_prompt.add_theme_constant_override("outline_size", 4)
	_mouse_prompt.visible = false
	_mouse_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_mouse_prompt)

	# 3-Choice Round Upgrade Overlay (touch-friendly big cards!)
	_upgrade_overlay = ColorRect.new()
	_upgrade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_upgrade_overlay.color = Color(0.03, 0.07, 0.14, 0.72)
	_upgrade_overlay.visible = false
	_hud.add_child(_upgrade_overlay)

	var up_vbox := VBoxContainer.new()
	up_vbox.set_anchors_preset(Control.PRESET_CENTER)
	up_vbox.offset_left = -355
	up_vbox.offset_right = 355
	up_vbox.offset_top = -175
	up_vbox.offset_bottom = 175
	up_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	up_vbox.add_theme_constant_override("separation", 20)
	_upgrade_overlay.add_child(up_vbox)

	var up_header := Label.new()
	up_header.text = "라운드 강화 선택 (1개 터치)"
	up_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	up_header.add_theme_font_size_override("font_size", 30)
	up_header.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	up_vbox.add_child(up_header)

	_upgrade_cards_box = HBoxContainer.new()
	_upgrade_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_upgrade_cards_box.add_theme_constant_override("separation", 18)
	up_vbox.add_child(_upgrade_cards_box)

	# Victory / Game Over overlay
	_overlay_panel = ColorRect.new()
	_overlay_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_panel.color = Color(0.04, 0.08, 0.14, 0.65)
	_overlay_panel.visible = false
	_hud.add_child(_overlay_panel)

	var modal := PanelContainer.new()
	modal.set_anchors_preset(Control.PRESET_CENTER)
	modal.offset_left = -220
	modal.offset_right = 220
	modal.offset_top = -155
	modal.offset_bottom = 155
	modal.add_theme_stylebox_override("panel", _make_glass_style(Color(0.07, 0.12, 0.20, 0.94), 16, 28, 22))
	_overlay_panel.add_child(modal)

	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", 14)
	modal.add_child(mv)

	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_title.add_theme_font_size_override("font_size", 32)
	mv.add_child(_overlay_title)

	_overlay_stats = Label.new()
	_overlay_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_stats.add_theme_font_size_override("font_size", 16)
	_overlay_stats.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0, 0.95))
	mv.add_child(_overlay_stats)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	mv.add_child(btn_row)

	_restart_btn = Button.new()
	_restart_btn.text = "다시 시작 (R)"
	_restart_btn.custom_minimum_size = Vector2(140, 46)
	_restart_btn.pressed.connect(func():
		if is_pvp_mode:
			if net and net.is_host:
				net.host_start_match()
		else:
			_start_new_game()
	)
	btn_row.add_child(_restart_btn)

	_continue_btn = Button.new()
	_continue_btn.text = "무한 라운드 계속"
	_continue_btn.custom_minimum_size = Vector2(150, 46)
	_continue_btn.pressed.connect(_continue_endless)
	btn_row.add_child(_continue_btn)

	_lobby_btn = Button.new()
	_lobby_btn.text = "로비로"
	_lobby_btn.custom_minimum_size = Vector2(110, 46)
	_lobby_btn.pressed.connect(_enter_lobby)
	btn_row.add_child(_lobby_btn)


# ==============================================================================
# LOBBY UI & PVP MULTIPLAYER LOOP
# ==============================================================================

func _style_glass_button(btn: Button, accent: Color, is_primary: bool = false) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(accent.r, accent.g, accent.b, 0.24 if is_primary else 0.12)
	n.corner_radius_top_left = 14
	n.corner_radius_top_right = 14
	n.corner_radius_bottom_left = 14
	n.corner_radius_bottom_right = 14
	n.border_width_left = 1
	n.border_width_top = 1
	n.border_width_right = 1
	n.border_width_bottom = 1
	n.border_color = Color(minf(accent.r + 0.25, 1.0), minf(accent.g + 0.25, 1.0), minf(accent.b + 0.25, 1.0), 0.58 if is_primary else 0.36)
	n.shadow_color = Color(0.02, 0.06, 0.14, 0.28)
	n.shadow_size = 8
	n.content_margin_left = 16
	n.content_margin_right = 16
	n.content_margin_top = 8
	n.content_margin_bottom = 8

	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(accent.r, accent.g, accent.b, 0.50 if is_primary else 0.32)
	h.border_color = Color(0.92, 0.98, 1.0, 0.80)

	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color(accent.r * 0.85, accent.g * 0.85, accent.b * 0.85, 0.58)

	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(0.15, 0.22, 0.32, 0.22)
	d.border_color = Color(0.5, 0.65, 0.8, 0.18)

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_stylebox_override("focus", h)
	btn.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.75, 0.85, 0.55))


func _style_glass_input(le: LineEdit) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.04, 0.10, 0.22, 0.28)
	n.corner_radius_top_left = 12
	n.corner_radius_top_right = 12
	n.corner_radius_bottom_left = 12
	n.corner_radius_bottom_right = 12
	n.border_width_left = 1
	n.border_width_top = 1
	n.border_width_right = 1
	n.border_width_bottom = 1
	n.border_color = Color(0.75, 0.90, 1.0, 0.32)
	n.content_margin_left = 14
	n.content_margin_right = 14
	n.content_margin_top = 6
	n.content_margin_bottom = 6

	var f := n.duplicate() as StyleBoxFlat
	f.bg_color = Color(0.07, 0.15, 0.28, 0.62)
	f.border_color = Color(0.45, 0.88, 1.0, 0.85)

	le.add_theme_stylebox_override("normal", n)
	le.add_theme_stylebox_override("focus", f)
	le.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))
	le.add_theme_color_override("font_placeholder_color", Color(0.72, 0.84, 0.96, 0.65))
	le.add_theme_font_size_override("font_size", 15)


func _attach_mobile_web_prompt(le: LineEdit, prompt_title: String) -> void:
	le.virtual_keyboard_enabled = true
	if not (OS.has_feature("web_android") or OS.has_feature("web_ios")):
		return
	le.gui_input.connect(func(ev: InputEvent):
		var tapped: bool = false
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			tapped = true
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			tapped = true
		if tapped and Engine.has_singleton("JavaScriptBridge"):
			var safe_cur: String = le.text.replace("\\", "\\\\").replace("'", "\\'")
			var res: Variant = JavaScriptBridge.eval("window.prompt('%s', '%s')" % [prompt_title, safe_cur])
			if res != null and str(res) != "<null>":
				le.text = str(res).substr(0, le.max_length)
	)


func _build_lobby_ui() -> void:
	_lobby_overlay = ColorRect.new()
	_lobby_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_overlay.color = Color(0.03, 0.06, 0.14, 1.0)
	_lobby_overlay.clip_contents = true
	_lobby_overlay.visible = false
	_hud.add_child(_lobby_overlay)

	# Aurora Snow Park background — zoomed 1.08x from top-left so bottom-right watermark is cropped out
	var bg_tex := TextureRect.new()
	bg_tex.texture = LOBBY_BG_TEX
	bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.pivot_offset = Vector2.ZERO
	bg_tex.scale = Vector2(1.08, 1.08)
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_overlay.add_child(bg_tex)

	# Subtle atmospheric tint for contrast
	var tint_rect := ColorRect.new()
	tint_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint_rect.color = Color(0.03, 0.07, 0.16, 0.14)
	tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_overlay.add_child(tint_rect)

	# Translucent Glass Frame & Drop Shadow
	var modal := PanelContainer.new()
	modal.set_anchors_preset(Control.PRESET_CENTER)
	modal.offset_left = -265
	modal.offset_right = 265
	modal.offset_top = -245
	modal.offset_bottom = 245
	var glass_frame := StyleBoxFlat.new()
	glass_frame.bg_color = Color(0.07, 0.16, 0.32, 0.34)
	glass_frame.corner_radius_top_left = 24
	glass_frame.corner_radius_top_right = 24
	glass_frame.corner_radius_bottom_left = 24
	glass_frame.corner_radius_bottom_right = 24
	glass_frame.border_width_left = 1
	glass_frame.border_width_top = 2
	glass_frame.border_width_right = 1
	glass_frame.border_width_bottom = 1
	glass_frame.border_color = Color(0.85, 0.96, 1.0, 0.62)
	glass_frame.shadow_color = Color(0.02, 0.06, 0.16, 0.42)
	glass_frame.shadow_size = 24
	glass_frame.content_margin_left = 30
	glass_frame.content_margin_right = 30
	glass_frame.content_margin_top = 26
	glass_frame.content_margin_bottom = 26
	modal.add_theme_stylebox_override("panel", glass_frame)
	_lobby_overlay.add_child(modal)

	var root_v := VBoxContainer.new()
	root_v.alignment = BoxContainer.ALIGNMENT_CENTER
	root_v.add_theme_constant_override("separation", 13)
	modal.add_child(root_v)

	var title := Label.new()
	title.text = "하모쌤의 스노우 파크"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.42, 0.78, 0.75))
	title.add_theme_constant_override("outline_size", 8)
	root_v.add_child(title)

	var sub := Label.new()
	sub.text = "오로라 설원 실시간 눈싸움  ·  %s" % GAME_VERSION
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.84, 0.95, 1.0, 0.92))
	root_v.add_child(sub)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color(0.82, 0.94, 1.0, 0.25)
	root_v.add_child(divider)

	# Main Lobby Menu Box
	_lobby_menu_box = VBoxContainer.new()
	_lobby_menu_box.add_theme_constant_override("separation", 12)
	root_v.add_child(_lobby_menu_box)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 10)
	_lobby_menu_box.add_child(nick_row)

	var nick_lbl := Label.new()
	nick_lbl.text = "닉네임"
	nick_lbl.custom_minimum_size = Vector2(64, 0)
	nick_lbl.add_theme_font_size_override("font_size", 15)
	nick_lbl.add_theme_color_override("font_color", Color(0.88, 0.96, 1.0, 0.95))
	nick_row.add_child(nick_lbl)

	_nick_input = LineEdit.new()
	_nick_input.text = "눈사람%d" % (randi() % 900 + 100)
	_nick_input.placeholder_text = "닉네임을 입력하세요"
	_nick_input.max_length = 12
	_nick_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nick_input.custom_minimum_size = Vector2(0, 42)
	_style_glass_input(_nick_input)
	_attach_mobile_web_prompt(_nick_input, "닉네임을 입력하세요 (한글/영문/숫자)")
	nick_row.add_child(_nick_input)

	var solo_btn := Button.new()
	solo_btn.text = "혼자 하기  (AI 산타 5라운드)"
	solo_btn.custom_minimum_size = Vector2(0, 50)
	solo_btn.add_theme_font_size_override("font_size", 16)
	_style_glass_button(solo_btn, Color(0.24, 0.74, 1.0), true)
	solo_btn.pressed.connect(_start_new_game)
	_lobby_menu_box.add_child(solo_btn)

	var host_btn := Button.new()
	host_btn.text = "멀티 대전 - 방 만들기  (PvP)"
	host_btn.custom_minimum_size = Vector2(0, 50)
	host_btn.add_theme_font_size_override("font_size", 16)
	_style_glass_button(host_btn, Color(0.45, 0.62, 1.0), false)
	host_btn.pressed.connect(func():
		_host_pw_box.visible = not _host_pw_box.visible
		if _host_pw_box.visible:
			_host_pw_input.text = ""
			_host_pw_input.grab_focus()
			_lobby_status_label.text = "방 만들기 비밀번호를 입력하세요."
		else:
			_lobby_status_label.text = ""
	)
	_lobby_menu_box.add_child(host_btn)

	_host_pw_box = HBoxContainer.new()
	_host_pw_box.add_theme_constant_override("separation", 10)
	_host_pw_box.visible = false
	_lobby_menu_box.add_child(_host_pw_box)

	_host_pw_input = LineEdit.new()
	_host_pw_input.placeholder_text = "방장 비밀번호 입력"
	_host_pw_input.secret = true
	_host_pw_input.max_length = 24
	_host_pw_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_pw_input.custom_minimum_size = Vector2(0, 44)
	_host_pw_input.text_submitted.connect(func(_t: String): _on_host_pvp_pressed())
	_style_glass_input(_host_pw_input)
	_attach_mobile_web_prompt(_host_pw_input, "방 만들기 비밀번호를 입력하세요")
	_host_pw_box.add_child(_host_pw_input)

	var host_confirm_btn := Button.new()
	host_confirm_btn.text = "확인"
	host_confirm_btn.custom_minimum_size = Vector2(100, 44)
	host_confirm_btn.add_theme_font_size_override("font_size", 15)
	_style_glass_button(host_confirm_btn, Color(0.32, 0.85, 0.72), true)
	host_confirm_btn.pressed.connect(_on_host_pvp_pressed)
	_host_pw_box.add_child(host_confirm_btn)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
	_lobby_menu_box.add_child(join_row)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "방 코드 4자리 (예: 4829)"
	_code_input.max_length = 6
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_input.custom_minimum_size = Vector2(0, 48)
	_code_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_style_glass_input(_code_input)
	_attach_mobile_web_prompt(_code_input, "4자리 방 코드를 입력하세요")
	join_row.add_child(_code_input)

	var join_btn := Button.new()
	join_btn.text = "방 입장"
	join_btn.custom_minimum_size = Vector2(120, 48)
	join_btn.add_theme_font_size_override("font_size", 16)
	_style_glass_button(join_btn, Color(0.28, 0.86, 0.68), false)
	join_btn.pressed.connect(_on_join_pvp_pressed)
	join_row.add_child(join_btn)

	_lobby_status_label = Label.new()
	_lobby_status_label.text = ""
	_lobby_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_status_label.add_theme_font_size_override("font_size", 14)
	_lobby_status_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42, 1.0))
	_lobby_menu_box.add_child(_lobby_status_label)

	# Room Waiting Box
	_lobby_room_box = VBoxContainer.new()
	_lobby_room_box.add_theme_constant_override("separation", 12)
	_lobby_room_box.visible = false
	root_v.add_child(_lobby_room_box)

	_room_code_label = Label.new()
	_room_code_label.text = "방 코드: ----"
	_room_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_code_label.add_theme_font_size_override("font_size", 28)
	_room_code_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.42, 1.0))
	_lobby_room_box.add_child(_room_code_label)

	_room_status_label = Label.new()
	_room_status_label.text = "연결 중..."
	_room_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_status_label.add_theme_font_size_override("font_size", 14)
	_room_status_label.add_theme_color_override("font_color", Color(0.78, 0.94, 1.0, 0.95))
	_lobby_room_box.add_child(_room_status_label)

	var plist_panel := PanelContainer.new()
	plist_panel.custom_minimum_size = Vector2(0, 150)
	plist_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.05, 0.10, 0.20, 0.48), 14, 16, 12))
	_lobby_room_box.add_child(plist_panel)

	var plist_scroll := ScrollContainer.new()
	plist_scroll.custom_minimum_size = Vector2(0, 126)
	plist_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	plist_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	plist_panel.add_child(plist_scroll)

	_room_players_label = Label.new()
	_room_players_label.text = "참가자 목록을 불러오는 중..."
	_room_players_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_players_label.add_theme_font_size_override("font_size", 15)
	_room_players_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0, 0.96))
	plist_scroll.add_child(_room_players_label)

	var rbtn_row := HBoxContainer.new()
	rbtn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rbtn_row.add_theme_constant_override("separation", 12)
	_lobby_room_box.add_child(rbtn_row)

	var leave_btn := Button.new()
	leave_btn.text = "나가기"
	leave_btn.custom_minimum_size = Vector2(130, 48)
	_style_glass_button(leave_btn, Color(0.95, 0.42, 0.42), false)
	leave_btn.pressed.connect(_on_leave_room_pressed)
	rbtn_row.add_child(leave_btn)

	_host_start_btn = Button.new()
	_host_start_btn.text = "대전 시작! (2명 이상)"
	_host_start_btn.custom_minimum_size = Vector2(215, 48)
	_host_start_btn.disabled = true
	_style_glass_button(_host_start_btn, Color(0.28, 0.82, 1.0), true)
	_host_start_btn.pressed.connect(func():
		if net and net.is_host:
			net.host_start_match()
	)
	rbtn_row.add_child(_host_start_btn)


func _enter_lobby() -> void:
	_in_lobby = true
	is_pvp_mode = false
	_game_ended = false
	_choosing_upgrade = false
	_round_transitioning = false
	if net:
		net.disconnect_room()
	_clear_all_dynamic_nodes()
	_apply_round_atmosphere(1)
	if _overlay_panel:
		_overlay_panel.visible = false
	if _upgrade_overlay:
		_upgrade_overlay.visible = false
	if _lobby_overlay:
		_lobby_overlay.visible = true
	if _lobby_menu_box:
		_lobby_menu_box.visible = true
	if _lobby_room_box:
		_lobby_room_box.visible = false
	if _lobby_status_label:
		_lobby_status_label.text = ""
	if _host_pw_box:
		_host_pw_box.visible = false
	if _host_pw_input:
		_host_pw_input.text = ""
	if player:
		player.combat_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_touch_mode(touch_ui_enabled)


func _on_host_pvp_pressed() -> void:
	if _host_pw_input == null or _host_pw_input.text.strip_edges() != HOST_CREATE_PASSWORD:
		_lobby_status_label.text = "방 만들기 비밀번호가 올바르지 않습니다!"
		return
	_host_pw_box.visible = false
	_host_pw_input.text = ""
	var code: String = net.host_room(_nick_input.text)
	_lobby_menu_box.visible = false
	_lobby_room_box.visible = true
	_room_code_label.text = "방 코드: %s" % code
	_host_start_btn.visible = true
	_host_start_btn.disabled = true


func _on_join_pvp_pressed() -> void:
	var code: String = _code_input.text.strip_edges()
	if code.length() < 4:
		_lobby_status_label.text = "4자리 방 코드를 입력해 주세요!"
		return
	_lobby_menu_box.visible = false
	_lobby_room_box.visible = true
	_room_code_label.text = "방 코드: %s" % code
	_room_players_label.text = "방에 접속 중..."
	_host_start_btn.visible = false
	net.join_room(code, _nick_input.text)


func _on_leave_room_pressed() -> void:
	if net:
		net.disconnect_room()
	_lobby_room_box.visible = false
	_lobby_menu_box.visible = true
	_lobby_status_label.text = ""


func _on_net_status_changed(text: String, is_error: bool) -> void:
	if _room_status_label:
		_room_status_label.text = text
		_room_status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45) if is_error else Color(0.75, 0.92, 1.0))
	if _lobby_status_label and _lobby_menu_box and _lobby_menu_box.visible:
		_lobby_status_label.text = text


func _on_net_room_ready(code: String, is_host_flag: bool) -> void:
	if _room_code_label:
		_room_code_label.text = "방 코드: %s" % code
	if _host_start_btn:
		_host_start_btn.visible = is_host_flag


func _on_net_roster_updated(p_dict: Dictionary) -> void:
	if _room_players_label:
		var lines: PackedStringArray = []
		var idx: int = 1
		for pid in p_dict.keys():
			var info: Dictionary = p_dict[pid]
			var tag: String = " (나)" if pid == net.my_id else ""
			lines.append("%d. %s%s" % [idx, str(info.get("name", "플레이어")), tag])
			idx += 1
		_room_players_label.text = "\n".join(lines) if not lines.is_empty() else "대기 중인 플레이어가 없습니다."
	if _host_start_btn and net and net.is_host:
		var enough: bool = p_dict.size() >= 2
		_host_start_btn.disabled = not enough
		_host_start_btn.text = "대전 시작! (%d명)" % p_dict.size() if enough else "대전 시작! (2명 이상)"
	if is_pvp_mode:
		for pid in p_dict.keys():
			if pid != net.my_id and not _remote_avatars.has(pid):
				_ensure_remote_avatar(pid)
		for existing_pid in _remote_avatars.keys():
			if not p_dict.has(existing_pid):
				var stale_av: Node = _remote_avatars[existing_pid]
				if is_instance_valid(stale_av):
					stale_av.queue_free()
				_remote_avatars.erase(existing_pid)
		_update_top_hud()


func _on_net_connection_lost(reason: String) -> void:
	if is_pvp_mode and not _in_lobby:
		_enter_lobby()
		if _lobby_status_label:
			_lobby_status_label.text = reason


func _on_pvp_match_started(round_num: int, spawn_map: Dictionary) -> void:
	is_pvp_mode = true
	_in_lobby = false
	_game_ended = false
	_choosing_upgrade = false
	shots_fired = 0
	shots_hit = 0
	total_kills = 0
	total_headshots = 0
	if _lobby_overlay:
		_lobby_overlay.visible = false
	if _overlay_panel:
		_overlay_panel.visible = false
	_begin_pvp_round(round_num, spawn_map)


func _on_pvp_round_started(round_num: int, spawn_map: Dictionary) -> void:
	if not is_pvp_mode:
		return
	net.current_pvp_round = round_num
	_begin_pvp_round(round_num, spawn_map)


func _begin_pvp_round(round_num: int, spawn_map: Dictionary) -> void:
	_pvp_respawn_timer = 0.0
	_clear_all_dynamic_nodes()
	_apply_round_atmosphere(round_num)

	# Spawn RemotePlayer avatars for all other peers
	for pid in net.players.keys():
		if pid == net.my_id:
			continue
		_ensure_remote_avatar(pid, spawn_map)

	# Spawn local player at assigned slot facing center
	if player:
		player.reset_for_new_game()
		var my_slot: int = int(spawn_map.get(net.my_id, 0))
		var my_sp: Vector3 = PVP_SPAWN_POINTS[my_slot % PVP_SPAWN_POINTS.size()]
		player.respawn_at(my_sp, Vector3(0.0, 0.85, 0.0))

	_apply_touch_mode(touch_ui_enabled)
	_update_top_hud()
	_show_banner("PVP ROUND %d" % round_num, "60초 데스매치! 최다 킬 달성 (3초 리스폰)", 2.2)
	SnowSfx.play_2d(self, "round_start", -5.0)


func _ensure_remote_avatar(pid: String, spawn_map: Dictionary = {}) -> CharacterBody3D:
	if _remote_avatars.has(pid) and is_instance_valid(_remote_avatars[pid]):
		return _remote_avatars[pid]
	if remotes_container == null or net == null or pid == net.my_id:
		return null
	var info: Dictionary = net.players.get(pid, {})
	var slot: int = int(spawn_map.get(pid, info.get("slot", _remote_avatars.size())))
	var sp: Vector3 = PVP_SPAWN_POINTS[slot % PVP_SPAWN_POINTS.size()]
	var avatar: CharacterBody3D = REMOTE_PLAYER_SCRIPT.new() as CharacterBody3D
	remotes_container.add_child(avatar)
	avatar.setup(pid, str(info.get("name", "상대")), slot, sp)
	_remote_avatars[pid] = avatar
	return avatar


func _do_pvp_respawn() -> void:
	if not is_pvp_mode or _in_lobby or _game_ended:
		return
	if net and net._round_ending:
		return
	var best_sp: Vector3 = PVP_SPAWN_POINTS[randi() % PVP_SPAWN_POINTS.size()]
	var best_min_d: float = -1.0
	for cand in PVP_SPAWN_POINTS:
		var min_d: float = 999.0
		for pid in _remote_avatars.keys():
			var av: Node3D = _remote_avatars[pid]
			if is_instance_valid(av) and av.get("is_alive"):
				min_d = minf(min_d, cand.distance_to(av.global_position))
		if min_d > best_min_d:
			best_min_d = min_d
			best_sp = cand
	if player:
		player.respawn_at(best_sp, Vector3(0.0, 0.85, 0.0))
	_apply_touch_mode(touch_ui_enabled)
	net.send_respawn(best_sp)
	_show_banner("부활!", "눈싸움에 복귀했습니다!", 1.1)


func _on_player_respawned_received(pid: String, spawn_pos: Vector3) -> void:
	if not is_pvp_mode:
		return
	if _remote_avatars.has(pid) and is_instance_valid(_remote_avatars[pid]):
		_remote_avatars[pid].reset_for_round(spawn_pos)


func _on_pvp_round_timer_updated(_sec_left: float) -> void:
	if is_pvp_mode and not _in_lobby and not _game_ended:
		_update_top_hud()


func _on_pvp_snowball_fired(origin: Vector3, vel: Vector3, dmg: float, radius: float, freeze_dur: float, splash_r: float) -> void:
	if is_pvp_mode and net and net.is_connected_to_room:
		net.send_throw(origin, vel, dmg, radius, freeze_dur, splash_r)


func _on_pvp_hit_landed(victim_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3) -> void:
	if is_pvp_mode and net and net.is_connected_to_room:
		net.send_hit(victim_id, dmg, headshot, freeze_dur, knock_dir)


func _on_remote_state_received(pid: String, pos: Vector3, yaw: float, crouch: bool, net_hp: float) -> void:
	if not is_pvp_mode or _in_lobby:
		return
	var avatar: CharacterBody3D = _ensure_remote_avatar(pid)
	if is_instance_valid(avatar):
		avatar.apply_network_state(pos, yaw, crouch, net_hp)


func _on_remote_throw_received(pid: String, origin: Vector3, vel: Vector3, dmg: float, radius: float, freeze_dur: float, splash_r: float) -> void:
	if not is_pvp_mode:
		return
	if _remote_avatars.has(pid) and is_instance_valid(_remote_avatars[pid]):
		_remote_avatars[pid].trigger_throw_anim()
	var shooter_node: Node = _remote_avatars.get(pid, null)
	var ball: Node3D = SNOWBALL_SCRIPT.new()
	ball.name = "EnemySnowball"
	get_tree().current_scene.add_child(ball)
	ball.setup(origin, vel, dmg, false, shooter_node, radius, freeze_dur, splash_r, true)


func _on_remote_hit_received(victim_id: String, attacker_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3) -> void:
	if not is_pvp_mode or not net:
		return
	if victim_id == net.my_id and player:
		player.take_damage(dmg, knock_dir, attacker_id, freeze_dur)
		SnowSfx.play_2d(self, "player_hit", -4.0, randf_range(0.92, 1.05))
		if headshot:
			_show_banner("헤드샷 피격!", "-%d HP" % int(roundf(dmg)), 0.9)
	elif _remote_avatars.has(victim_id) and is_instance_valid(_remote_avatars[victim_id]):
		_remote_avatars[victim_id].show_hit_feedback(headshot)


func _on_player_eliminated_received(victim_id: String, attacker_id: String) -> void:
	if not is_pvp_mode:
		return
	var v_name: String = _resolve_pvp_name(victim_id)
	if _remote_avatars.has(victim_id) and is_instance_valid(_remote_avatars[victim_id]):
		_remote_avatars[victim_id].play_ko_then_hide()
	_add_kill_log(attacker_id, victim_id)
	if net and attacker_id == net.my_id:
		total_kills += 1
		SnowSfx.play_2d(self, "enemy_ko", -4.5)
		_show_banner("처치 성공! (+1킬)", "%s 님을 쓰러뜨렸습니다!" % v_name, 1.5)
	_update_top_hud()


func _resolve_pvp_name(pid: String) -> String:
	if pid.is_empty():
		return ""
	if net and pid == net.my_id:
		return net.my_name
	if net and net.players.has(pid):
		return str(net.players[pid].get("name", "상대"))
	if _remote_avatars.has(pid) and is_instance_valid(_remote_avatars[pid]):
		return _remote_avatars[pid].player_name
	return "상대"


func _add_kill_log(attacker_id: String, victim_id: String) -> void:
	if _kill_log_box == null or not is_pvp_mode:
		return
	_kill_log_box.visible = true
	var v_name: String = _resolve_pvp_name(victim_id)
	var a_name: String = _resolve_pvp_name(attacker_id)
	var entry := PanelContainer.new()
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.size_flags_horizontal = Control.SIZE_SHRINK_END
	var my_kill: bool = (net != null and attacker_id == net.my_id)
	var my_death: bool = (net != null and victim_id == net.my_id)
	var bg := Color(0.10, 0.24, 0.36, 0.78) if my_kill else (Color(0.32, 0.10, 0.14, 0.78) if my_death else Color(0.06, 0.11, 0.20, 0.70))
	var style := _make_glass_style(bg, 10, 12, 6)
	style.border_color = Color(0.45, 0.90, 1.0, 0.75) if my_kill else (Color(1.0, 0.45, 0.48, 0.75) if my_death else Color(0.75, 0.90, 1.0, 0.30))
	entry.add_theme_stylebox_override("panel", style)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 13)
	if a_name.is_empty() or attacker_id == victim_id:
		lbl.text = "❄ %s 탈락" % v_name
	else:
		lbl.text = "%s  ▶  %s" % [a_name, v_name]
	var col := Color(0.65, 0.96, 1.0, 1.0) if my_kill else (Color(1.0, 0.72, 0.72, 1.0) if my_death else Color(0.95, 0.98, 1.0, 0.95))
	lbl.add_theme_color_override("font_color", col)
	entry.add_child(lbl)
	_kill_log_box.add_child(entry)

	while _kill_log_box.get_child_count() > 4:
		var oldest: Node = _kill_log_box.get_child(0)
		_kill_log_box.remove_child(oldest)
		oldest.queue_free()

	var tw := entry.create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(entry, "modulate:a", 0.0, 0.6)
	tw.tween_callback(entry.queue_free)


func _on_pvp_round_ended(winner_id: String, winner_name: String, round_num: int, match_over: bool) -> void:
	if not is_pvp_mode:
		return
	_pvp_respawn_timer = 0.0
	if player:
		player.combat_enabled = false
	_update_top_hud()

	if match_over:
		_game_ended = true
		if _touch_controls:
			_touch_controls.reset_inputs()
			_touch_controls.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_on_mouse_capture_changed(false)
		var i_won: bool = (net != null and winner_id == net.my_id)
		SnowSfx.play_2d(self, "round_clear" if i_won else "game_over", -4.0)
		_show_pvp_result_overlay(winner_name, i_won)
		return

	_show_banner("ROUND %d 승리: %s!" % [round_num, winner_name], "잠시 후 다음 라운드가 시작됩니다...", 2.4)
	SnowSfx.play_2d(self, "round_clear", -5.0)
	if net and net.is_host:
		await get_tree().create_timer(2.8).timeout
		if is_pvp_mode and not _in_lobby and not _game_ended and is_inside_tree():
			net.host_start_next_round(round_num + 1)


func _show_pvp_result_overlay(champion_name: String, i_won: bool) -> void:
	_overlay_title.text = "최종 우승: %s!" % champion_name
	_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35, 1.0) if i_won else Color(0.75, 0.92, 1.0, 1.0))

	var board: PackedStringArray = []
	if net:
		for pid in net.players.keys():
			var info: Dictionary = net.players[pid]
			board.append("%s : %d승 (처치 %d)" % [str(info.get("name", "?")), int(info.get("wins", 0)), int(info.get("kills", 0))])
	_overlay_stats.text = "\n".join(board)
	if _restart_btn:
		_restart_btn.visible = (net != null and net.is_host)
	_continue_btn.visible = false
	_overlay_panel.visible = true
