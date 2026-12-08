class_name SnowSfx
extends RefCounted

const SAMPLE_RATE: int = 22050
const MAX_CONCURRENT_SFX: int = 12
const DEDUP_WINDOW_MSEC: int = 45

static var _cache: Dictionary = {}
static var _active_count: int = 0
static var _last_played_msec: Dictionary = {}


static func play_2d(parent: Node, sound_name: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var now: int = Time.get_ticks_msec()
	if _last_played_msec.has(sound_name) and (now - int(_last_played_msec[sound_name])) < DEDUP_WINDOW_MSEC:
		return
	if _active_count >= MAX_CONCURRENT_SFX:
		return
	var stream: AudioStreamWAV = _get_stream(sound_name)
	if stream == null:
		return
	_last_played_msec[sound_name] = now
	_active_count += 1
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	parent.get_tree().root.add_child(player)
	player.finished.connect(func():
		_active_count = maxi(0, _active_count - 1)
		player.queue_free()
	)
	player.play()


static func _get_stream(sound_name: String) -> AudioStreamWAV:
	if _cache.has(sound_name):
		return _cache[sound_name]
	var stream: AudioStreamWAV
	match sound_name:
		"throw":
			stream = _make_whoosh(0.14, 900.0, 320.0)
		"special":
			stream = _make_whoosh(0.24, 1400.0, 420.0)
		"snow_impact":
			stream = _make_crunch(0.12, 0.55)
		"footstep":
			stream = _make_crunch(0.085, 0.34)
		"enemy_hit":
			stream = _make_tones([660.0, 880.0], 0.065, 0.44)
		"headshot":
			stream = _make_tones([1046.5, 1318.5, 1568.0], 0.06, 0.50)
		"freeze":
			stream = _make_tones([1396.9, 1760.0, 2093.0], 0.07, 0.38)
		"enemy_ko":
			stream = _make_tones([523.25, 659.25, 783.99, 1046.5], 0.075, 0.48)
		"pickup":
			stream = _make_tones([587.33, 880.0, 1174.66], 0.08, 0.45)
		"upgrade":
			stream = _make_tones([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.075, 0.46)
		"player_hit":
			stream = _make_thud(0.22, 160.0, 58.0)
		"round_start":
			stream = _make_tones([440.0, 554.37, 659.25], 0.12, 0.4)
		"round_clear":
			stream = _make_tones([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.10, 0.45)
		"game_over":
			stream = _make_tones([392.0, 349.23, 311.13, 261.63], 0.18, 0.45)
		_:
			return null
	_cache[sound_name] = stream
	return stream


static func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	wav.data = bytes
	return wav


static func _make_whoosh(duration: float, start_freq: float, end_freq: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(t * PI) * (1.0 - t * 0.4)
		var freq: float = lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.18)
		samples[i] = (lp * 0.55 + sin(phase) * 0.25) * env * 0.6
	return _make_wav(samples)


static func _make_crunch(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 108
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 2.2)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.32)
		samples[i] = lp * env * gain
	return _make_wav(samples)


static func _make_thud(duration: float, start_freq: float, end_freq: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 1.7)
		var freq: float = lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var crunch: float = rng.randf_range(-1.0, 1.0) * 0.25 * pow(1.0 - t, 3.0)
		samples[i] = (sin(phase) * 0.75 + crunch) * env * 0.75
	return _make_wav(samples)


static func _make_tones(freqs: Array, note_len: float, gain: float) -> AudioStreamWAV:
	var note_samples: int = int(note_len * SAMPLE_RATE)
	var total: int = note_samples * freqs.size()
	var samples := PackedFloat32Array()
	samples.resize(total)
	for n_idx in range(freqs.size()):
		var freq: float = float(freqs[n_idx])
		for i in range(note_samples):
			var t: float = float(i) / float(note_samples)
			var env: float = minf(t * 20.0, 1.0) * pow(1.0 - t, 1.4)
			var time_s: float = float(i) / float(SAMPLE_RATE)
			var wave: float = sin(TAU * freq * time_s) * 0.75 + sin(TAU * freq * 2.0 * time_s) * 0.25
			samples[n_idx * note_samples + i] = wave * env * gain
	return _make_wav(samples)
