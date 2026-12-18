extends Node
## Âm thanh: SFX tổng hợp bằng tools/make_sfx.py và nhạc nền lặp. Bật/tắt tiếng.

var muted := false
var streams := {}
var pool: Array = []
var amb: AudioStreamPlayer
var volume_db := -4.0

const NAMES := ["card", "summon", "sacrifice", "hit", "poison", "heal", "mutation", "evolution", "win", "lose", "click", "deny", "drip"]

func _ready() -> void:
	for n in NAMES:
		var p := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(p):
			streams[n] = load(p)
	for i in 10:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		pool.append(pl)
	amb = AudioStreamPlayer.new()
	add_child(amb)
	var ap := "res://assets/sfx/ambience.wav"
	if ResourceLoader.exists(ap):
		var s := load(ap) as AudioStreamWAV
		if s:
			s = s.duplicate()
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = s.data.size() / (2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 1)
			amb.stream = s
			amb.volume_db = -9.0
			amb.play()

func play(name: String, vol: float = 0.0, pitch: float = 1.0) -> void:
	if muted or not streams.has(name):
		return
	for p in pool:
		if not p.playing:
			p.stream = streams[name]
			p.volume_db = volume_db + vol
			p.pitch_scale = pitch
			p.play()
			return

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)
