class_name PvpNetworkManager
extends Node

signal status_changed(text: String, is_error: bool)
signal room_ready(room_code: String, is_host: bool)
signal roster_updated(players: Dictionary)
signal match_started(round_num: int, spawn_map: Dictionary)
signal round_started(round_num: int, spawn_map: Dictionary)
signal round_ended(winner_id: String, winner_name: String, round_num: int, match_over: bool)
signal remote_state_received(peer_id: String, pos: Vector3, yaw: float, crouch: bool, hp: float)
signal remote_throw_received(peer_id: String, origin: Vector3, vel: Vector3, dmg: float, radius: float, freeze_dur: float, splash_r: float)
signal remote_hit_received(victim_id: String, attacker_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3)
signal player_eliminated_received(victim_id: String, attacker_id: String)
signal player_respawned_received(peer_id: String, spawn_pos: Vector3)
signal round_timer_updated(seconds_left: float)
signal connection_lost(reason: String)

const ROUND_DURATION_SEC: float = 60.0
const KILLS_TO_WIN_ROUND: int = 7
const WINS_TO_CHAMPION: int = 3

const MQTT_SCRIPT := preload("res://scripts/mqtt_ws_client.gd")

const FALLBACK_BROKERS: Array[String] = [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://mqtt.eclipseprojects.io:443/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:443",
]

var mqtt = MQTT_SCRIPT.new()
var my_id: String = ""
var my_name: String = "플레이어"
var room_code: String = ""
var is_host: bool = false
var is_connected_to_room: bool = false
var match_active: bool = false

# peer_id -> {"name": String, "wins": int, "kills": int, "alive": bool, "slot": int, "last_seen": float}
var players: Dictionary = {}

var _broker_idx: int = 0
var _connect_timeout: float = 0.0
var _heartbeat_timer: float = 0.0
var _join_retry_timer: float = 0.0
var _roster_dirty: bool = false
var _roster_debounce_timer: float = 0.0
var _host_id: String = ""
var _next_slot: int = 0
var round_time_left: float = ROUND_DURATION_SEC
var _last_emitted_timer_sec: int = -1
var _round_ending: bool = false
var _elim_seq: int = 0
var _seen_elims: Dictionary = {}


func _ready() -> void:
	my_id = "p_%d_%d" % [randi() % 900000 + 100000, Time.get_ticks_msec() % 10000]
	mqtt.mqtt_connected.connect(_on_mqtt_connected)
	mqtt.mqtt_subscribed.connect(_on_mqtt_subscribed)
	mqtt.mqtt_disconnected.connect(_on_mqtt_disconnected)
	mqtt.mqtt_message.connect(_on_mqtt_message)


func _process(delta: float) -> void:
	mqtt.poll(delta)

	if mqtt.connecting and not mqtt.is_mqtt_ready:
		_connect_timeout += delta
		if _connect_timeout > 10.0:
			_try_next_broker("서버 응답 지연, 예비 채널 연결 중...")
	elif is_connected_to_room:
		if not is_host and not players.has(my_id):
			_join_retry_timer += delta
			if _join_retry_timer >= 1.5:
				_join_retry_timer = 0.0
				_publish_json("join", {"id": my_id, "name": my_name})
		if is_host and _roster_dirty:
			_roster_debounce_timer += delta
			if _roster_debounce_timer >= 0.35:
				_roster_dirty = false
				_roster_debounce_timer = 0.0
				_publish_json("roster", {"host": my_id, "players": players, "active": match_active})
		_heartbeat_timer += delta
		if _heartbeat_timer >= 2.5:
			_heartbeat_timer = 0.0
			_publish_json("hb", {"id": my_id, "name": my_name})
			if is_host:
				_prune_stale_players()
				if match_active and not _round_ending:
					_publish_json("sync_t", {"t": snappedf(round_time_left, 0.2)})

	if is_connected_to_room and match_active and not _round_ending:
		round_time_left = maxf(0.0, round_time_left - delta)
		var cur_sec: int = int(ceilf(round_time_left))
		if cur_sec != _last_emitted_timer_sec:
			_last_emitted_timer_sec = cur_sec
			round_timer_updated.emit(round_time_left)
		if is_host and round_time_left <= 0.0:
			_finish_pvp_round()


func host_room(player_name: String) -> String:
	disconnect_room()
	my_name = player_name.strip_edges()
	if my_name.is_empty():
		my_name = "방장"
	is_host = true
	_host_id = my_id
	room_code = "%04d" % (randi() % 9000 + 1000)
	_next_slot = 0
	players.clear()
	players[my_id] = {
		"name": my_name,
		"wins": 0,
		"kills": 0,
		"round_kills": 0,
		"alive": true,
		"slot": _allocate_slot(),
		"last_seen": _now_sec(),
	}
	_start_broker_connect()
	return room_code


func join_room(code: String, player_name: String) -> void:
	disconnect_room()
	room_code = code.strip_edges()
	my_name = player_name.strip_edges()
	if my_name.is_empty():
		my_name = "도전자"
	is_host = false
	_host_id = ""
	players.clear()
	_start_broker_connect()


func disconnect_room() -> void:
	if is_connected_to_room and not room_code.is_empty():
		_publish_json("leave", {"id": my_id})
	mqtt.close()
	is_connected_to_room = false
	match_active = false
	room_code = ""
	players.clear()
	_seen_elims.clear()


func _start_broker_connect() -> void:
	_broker_idx = 0
	_connect_timeout = 0.0
	status_changed.emit("중계 서버 연결 중...", false)
	var err: Error = mqtt.connect_broker(FALLBACK_BROKERS[0])
	if err != OK:
		_try_next_broker("연결 실패, 예비 채널 시도 중...")


func _try_next_broker(msg: String) -> void:
	_broker_idx += 1
	_connect_timeout = 0.0
	if _broker_idx < FALLBACK_BROKERS.size():
		status_changed.emit(msg, false)
		mqtt.connect_broker(FALLBACK_BROKERS[_broker_idx])
	else:
		mqtt.close()
		status_changed.emit("네트워크 연결 실패. 인터넷 상태를 확인해 주세요.", true)


func _on_mqtt_connected() -> void:
	_connect_timeout = 0.0
	status_changed.emit("방(%s) 입장 중..." % room_code, false)
	mqtt.subscribe(_topic("#"))


func _on_mqtt_subscribed() -> void:
	is_connected_to_room = true
	_join_retry_timer = 0.0
	room_ready.emit(room_code, is_host)
	if is_host:
		status_changed.emit("방 코드 [%s] 대기 중 (친구에게 코드를 알려주세요!)" % room_code, false)
		_broadcast_roster(true)
		roster_updated.emit(players)
	else:
		status_changed.emit("방장 응답 대기 중...", false)
		_publish_json("join", {"id": my_id, "name": my_name})


func _on_mqtt_disconnected() -> void:
	if mqtt.connecting and not is_connected_to_room:
		_try_next_broker("예비 중계 채널로 재연결 중...")
	elif is_connected_to_room:
		var was_in_match: bool = match_active
		is_connected_to_room = false
		match_active = false
		_round_ending = false
		status_changed.emit("서버와 연결이 끊어졌습니다.", true)
		if was_in_match:
			connection_lost.emit("네트워크 연결이 끊어져 로비로 돌아갑니다.")


func _topic(sub: String) -> String:
	return "snowpark/pvp/%s/%s" % [room_code, sub]


func _publish_json(sub: String, data: Dictionary) -> void:
	if not is_connected_to_room or not mqtt.is_mqtt_ready:
		return
	data["sid"] = my_id
	mqtt.publish(_topic(sub), JSON.stringify(data))


func _allocate_slot() -> int:
	var s: int = _next_slot
	_next_slot += 1
	return s


func _now_sec() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _prune_stale_players() -> void:
	if not is_host:
		return
	var now: float = _now_sec()
	var changed: bool = false
	for pid in players.keys():
		if pid == my_id:
			continue
		if now - float(players[pid].get("last_seen", now)) > 14.0:
			players.erase(pid)
			changed = true
	if changed:
		_broadcast_roster()
		roster_updated.emit(players)
		if match_active:
			_check_round_winner()


func _broadcast_roster(immediate: bool = false) -> void:
	if not is_host:
		return
	if immediate:
		_roster_dirty = false
		_roster_debounce_timer = 0.0
		_publish_json("roster", {"host": my_id, "players": players, "active": match_active})
	else:
		_roster_dirty = true


# --- Outgoing Game Messages ---

func host_start_match() -> void:
	if not is_host or not is_connected_to_room:
		return
	match_active = true
	current_pvp_round = 1
	round_time_left = ROUND_DURATION_SEC
	_round_ending = false
	_seen_elims.clear()
	for pid in players.keys():
		players[pid]["wins"] = 0
		players[pid]["kills"] = 0
		players[pid]["round_kills"] = 0
		players[pid]["alive"] = true
	var spawn_map: Dictionary = _build_spawn_map()
	_broadcast_roster(true)
	_publish_json("start", {"round": 1, "spawns": spawn_map, "t": ROUND_DURATION_SEC})
	match_started.emit(1, spawn_map)


func host_start_next_round(round_num: int) -> void:
	if not is_host or not is_connected_to_room:
		return
	round_time_left = ROUND_DURATION_SEC
	_round_ending = false
	_seen_elims.clear()
	for pid in players.keys():
		players[pid]["round_kills"] = 0
		players[pid]["alive"] = true
	var spawn_map: Dictionary = _build_spawn_map()
	_broadcast_roster(true)
	_publish_json("round_start", {"round": round_num, "spawns": spawn_map, "t": ROUND_DURATION_SEC})
	round_started.emit(round_num, spawn_map)


func _build_spawn_map() -> Dictionary:
	var m: Dictionary = {}
	var idx: int = 0
	for pid in players.keys():
		m[pid] = idx
		idx += 1
	return m


func send_my_state(pos: Vector3, yaw: float, crouch: bool, hp: float) -> void:
	_publish_json("state", {
		"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"y": snappedf(yaw, 0.005),
		"c": 1 if crouch else 0,
		"hp": snappedf(hp, 0.5),
	})


func send_throw(origin: Vector3, vel: Vector3, dmg: float, radius: float, freeze_dur: float, splash_r: float) -> void:
	_publish_json("throw", {
		"o": [snappedf(origin.x, 0.01), snappedf(origin.y, 0.01), snappedf(origin.z, 0.01)],
		"v": [snappedf(vel.x, 0.01), snappedf(vel.y, 0.01), snappedf(vel.z, 0.01)],
		"d": snappedf(dmg, 0.5),
		"r": snappedf(radius, 0.01),
		"fz": snappedf(freeze_dur, 0.1),
		"sp": snappedf(splash_r, 0.1),
	})


func send_hit(victim_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3) -> void:
	_publish_json("hit", {
		"vid": victim_id,
		"aid": my_id,
		"d": snappedf(dmg, 0.5),
		"hs": 1 if headshot else 0,
		"fz": snappedf(freeze_dur, 0.1),
		"k": [snappedf(knock_dir.x, 0.01), snappedf(knock_dir.y, 0.01), snappedf(knock_dir.z, 0.01)],
	})


func send_eliminated(attacker_id: String) -> void:
	_elim_seq += 1
	var eid: String = "%s_%d" % [my_id, _elim_seq]
	var payload := {"vid": my_id, "aid": attacker_id, "eid": eid}
	_publish_json("elim", payload)
	if is_host:
		_handle_elimination(my_id, attacker_id, eid)
	else:
		_seen_elims[eid] = true
		# Redundant retry in case QoS-0 MQTT packet dropped
		var tree := get_tree()
		if tree:
			tree.create_timer(0.35).timeout.connect(func():
				if is_connected_to_room and match_active and not _round_ending:
					_publish_json("elim", payload)
			)


func send_respawn(spawn_pos: Vector3) -> void:
	_publish_json("respawn", {
		"p": [snappedf(spawn_pos.x, 0.01), snappedf(spawn_pos.y, 0.01), snappedf(spawn_pos.z, 0.01)]
	})
	if is_host and players.has(my_id):
		players[my_id]["alive"] = true
		_broadcast_roster()


# --- Incoming MQTT Message Routing ---

func _on_mqtt_message(topic: String, payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed as Dictionary
	var sid: String = str(d.get("sid", ""))
	if sid == my_id:
		return

	var parts: PackedStringArray = topic.split("/")
	if parts.size() < 4:
		return
	var sub: String = parts[3]

	match sub:
		"join":
			if is_host and not sid.is_empty():
				var p_name: String = str(d.get("name", "도전자"))
				if not players.has(sid):
					players[sid] = {
						"name": p_name,
						"wins": 0,
						"kills": 0,
						"round_kills": 0,
						"alive": not match_active,
						"slot": _allocate_slot(),
						"last_seen": _now_sec(),
					}
				else:
					players[sid]["name"] = p_name
					players[sid]["last_seen"] = _now_sec()
				_broadcast_roster()
				roster_updated.emit(players)
		"hb":
			if is_host and players.has(sid):
				players[sid]["last_seen"] = _now_sec()
		"leave":
			if is_host and players.has(sid):
				players.erase(sid)
				_broadcast_roster()
				roster_updated.emit(players)
				if match_active:
					_check_round_winner()
		"roster":
			if not is_host:
				_host_id = str(d.get("host", ""))
				var active_flag: bool = bool(d.get("active", false))
				var incoming: Variant = d.get("players", {})
				if incoming is Dictionary:
					players = (incoming as Dictionary).duplicate(true)
					roster_updated.emit(players)
				if players.has(my_id):
					if active_flag and not match_active:
						match_active = true
						_round_ending = false
						match_started.emit(maxi(current_pvp_round, 1), _build_spawn_map())
					else:
						status_changed.emit("방 [%s] 입장 완료! 방장이 시작하길 기다리는 중..." % room_code, false)
		"start":
			if not is_host:
				match_active = true
				current_pvp_round = 1
				_round_ending = false
				_seen_elims.clear()
				round_time_left = float(d.get("t", ROUND_DURATION_SEC))
				var r_num: int = int(d.get("round", 1))
				var sp: Dictionary = d.get("spawns", {})
				match_started.emit(r_num, sp)
		"round_start":
			if not is_host:
				match_active = true
				_round_ending = false
				_seen_elims.clear()
				round_time_left = float(d.get("t", ROUND_DURATION_SEC))
				var r_num: int = int(d.get("round", 1))
				var sp: Dictionary = d.get("spawns", {})
				round_started.emit(r_num, sp)
		"sync_t":
			if not is_host and match_active:
				round_time_left = float(d.get("t", round_time_left))
		"round_end":
			if not is_host:
				_round_ending = true
				var wid: String = str(d.get("wid", ""))
				var wname: String = str(d.get("wname", ""))
				var r_num: int = int(d.get("round", 1))
				var m_over: bool = bool(d.get("over", false))
				if m_over:
					match_active = false
				var incoming_p: Variant = d.get("players", null)
				if incoming_p is Dictionary:
					players = (incoming_p as Dictionary).duplicate(true)
					roster_updated.emit(players)
				round_ended.emit(wid, wname, r_num, m_over)
		"state":
			var p_arr: Array = d.get("p", [0, 0, 0])
			if p_arr.size() == 3:
				var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
				var yaw: float = float(d.get("y", 0.0))
				var crouch: bool = int(d.get("c", 0)) == 1
				var hp: float = float(d.get("hp", 100.0))
				remote_state_received.emit(sid, pos, yaw, crouch, hp)
		"throw":
			var o_arr: Array = d.get("o", [0, 0, 0])
			var v_arr: Array = d.get("v", [0, 0, 0])
			if o_arr.size() == 3 and v_arr.size() == 3:
				var o := Vector3(float(o_arr[0]), float(o_arr[1]), float(o_arr[2]))
				var v := Vector3(float(v_arr[0]), float(v_arr[1]), float(v_arr[2]))
				remote_throw_received.emit(
					sid, o, v,
					float(d.get("d", 20.0)),
					float(d.get("r", 0.14)),
					float(d.get("fz", 0.0)),
					float(d.get("sp", 0.0))
				)
		"hit":
			var vid: String = str(d.get("vid", ""))
			var aid: String = str(d.get("aid", sid))
			var k_arr: Array = d.get("k", [0, 0, 0])
			var k_dir := Vector3(float(k_arr[0]), float(k_arr[1]), float(k_arr[2])) if k_arr.size() == 3 else Vector3.ZERO
			remote_hit_received.emit(
				vid, aid,
				float(d.get("d", 20.0)),
				int(d.get("hs", 0)) == 1,
				float(d.get("fz", 0.0)),
				k_dir
			)
		"elim":
			var vid: String = str(d.get("vid", sid))
			var aid: String = str(d.get("aid", ""))
			var eid: String = str(d.get("eid", ""))
			if not eid.is_empty():
				if _seen_elims.has(eid):
					return
				_seen_elims[eid] = true
			player_eliminated_received.emit(vid, aid)
			if is_host:
				_handle_elimination(vid, aid, eid)
		"kill_event":
			if not is_host:
				var vid: String = str(d.get("vid", ""))
				var aid: String = str(d.get("aid", ""))
				var eid: String = str(d.get("eid", ""))
				if not eid.is_empty():
					if _seen_elims.has(eid):
						return
					_seen_elims[eid] = true
				player_eliminated_received.emit(vid, aid)
		"respawn":
			var rp_arr: Array = d.get("p", [0, 0.85, 0])
			var rpos := Vector3(float(rp_arr[0]), float(rp_arr[1]), float(rp_arr[2])) if rp_arr.size() == 3 else Vector3(0.0, 0.85, 0.0)
			if is_host and players.has(sid):
				players[sid]["alive"] = true
				_broadcast_roster()
			player_respawned_received.emit(sid, rpos)


func _handle_elimination(victim_id: String, attacker_id: String, elim_id: String = "") -> void:
	if not is_host or not match_active or _round_ending:
		return
	if not elim_id.is_empty():
		if _seen_elims.has(elim_id):
			return
		_seen_elims[elim_id] = true
	if players.has(victim_id):
		players[victim_id]["alive"] = false
	if not attacker_id.is_empty() and attacker_id != victim_id and players.has(attacker_id):
		players[attacker_id]["kills"] = int(players[attacker_id].get("kills", 0)) + 1
		players[attacker_id]["round_kills"] = int(players[attacker_id].get("round_kills", 0)) + 1
	_publish_json("kill_event", {"vid": victim_id, "aid": attacker_id, "eid": elim_id})
	_broadcast_roster()
	roster_updated.emit(players)
	if not attacker_id.is_empty() and players.has(attacker_id):
		if int(players[attacker_id].get("round_kills", 0)) >= KILLS_TO_WIN_ROUND:
			_finish_pvp_round()


var current_pvp_round: int = 1


func _check_round_winner() -> void:
	if not is_host or not match_active:
		return
	if players.size() <= 1:
		_finish_pvp_round()


func _finish_pvp_round() -> void:
	if not is_host or not match_active or _round_ending:
		return
	_round_ending = true

	var best_id: String = ""
	var best_rk: int = -1
	var tie: bool = false
	for pid in players.keys():
		var rk: int = int(players[pid].get("round_kills", 0))
		if rk > best_rk:
			best_rk = rk
			best_id = pid
			tie = false
		elif rk == best_rk:
			tie = true

	var wid: String = "" if (tie or best_rk <= 0) else best_id
	var wname: String = str(players[wid].get("name", "무승부")) if not wid.is_empty() and players.has(wid) else "무승부"
	if not wid.is_empty() and players.has(wid):
		players[wid]["wins"] = int(players[wid].get("wins", 0)) + 1

	var match_over: bool = (players.size() <= 1) or ((not wid.is_empty()) and int(players[wid].get("wins", 0)) >= WINS_TO_CHAMPION)
	if players.size() <= 1 and wid.is_empty() and players.size() == 1:
		var solo_id: String = str(players.keys()[0])
		wid = solo_id
		wname = "%s (상대 퇴장)" % str(players[solo_id].get("name", "플레이어"))
	var finished_round: int = current_pvp_round
	if not match_over:
		current_pvp_round += 1
	else:
		current_pvp_round = 1
		match_active = false
	_publish_json("round_end", {
		"wid": wid,
		"wname": wname,
		"round": finished_round,
		"over": match_over,
		"players": players,
	})
	roster_updated.emit(players)
	round_ended.emit(wid, wname, finished_round, match_over)
