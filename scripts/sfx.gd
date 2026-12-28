class_name Sfx
extends Node
## Zvuky generované priamo v kóde (bez zvukových súborov):
## select, match, error, clear, shuffle. Vypínajú sa v Nastaveniach.

const RATE := 44100
var streams := {}
var players: Array = []
var _next := 0


func _ready() -> void:
	streams["select"] = _tone([[1320.0, 0.045]], 0.25, 0.35)
	streams["match"] = _tone([[659.25, 0.07], [987.77, 0.16]], 0.5, 0.45)
	streams["error"] = _tone([[196.0, 0.11]], 0.0, 0.3, true)
	streams["clear"] = _tone([[523.25, 0.09], [659.25, 0.09], [783.99, 0.09], [1046.5, 0.28]], 0.45, 0.45)
	streams["shuffle"] = _noise(0.22, 0.25)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func play(name: String, pitch := 1.0) -> void:
	if not Settings.sound or not streams.has(name):
		return
	var p: AudioStreamPlayer = players[_next]
	_next = (_next + 1) % players.size()
	p.stream = streams[name]
	p.pitch_scale = pitch
	p.play()


## notes = [[frekvencia, dĺžka_s], ...]; harm = podiel 2. harmonickej (zvonivosť)
func _tone(notes: Array, harm: float, vol: float, square := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	for n in notes:
		var f: float = n[0]
		var count := int(RATE * float(n[1]))
		for i in count:
			var t := float(i) / RATE
			var env := minf(1.0, i / (RATE * 0.004)) * exp(-t * (6.0 / float(n[1])) * 0.55)
			var s := sin(TAU * f * t) + harm * sin(TAU * f * 2.0 * t) * 0.5
			if square:
				s = signf(sin(TAU * f * t)) * 0.6 + sin(TAU * f * 0.5 * t) * 0.4
			var v := int(clampf(s * env * vol, -1.0, 1.0) * 32767.0)
			data.append(v & 0xFF)
			data.append((v >> 8) & 0xFF)
	return _wav(data)


func _noise(length: float, vol: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(RATE * length)
	var last := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var t := float(i) / count
		var env := sin(PI * t)
		var k := lerpf(0.05, 0.35, t)   # „šuch“ – filter sa otvára
		last = lerpf(last, rng.randf_range(-1.0, 1.0), k)
		var v := int(clampf(last * env * vol * 2.0, -1.0, 1.0) * 32767.0)
		data.append(v & 0xFF)
		data.append((v >> 8) & 0xFF)
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
