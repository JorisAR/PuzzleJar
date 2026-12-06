extends Node
## All sound is synthesised at startup, so there are no audio assets to ship.

const RATE := 22050
const SCALE: Array[int] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]

var _bank := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_bank["tap"] = _sweep(520.0, 760.0, 0.06, 0.35)
	_bank["pop"] = _sweep(320.0, 880.0, 0.09, 0.5)
	_bank["plop"] = _sweep(620.0, 240.0, 0.12, 0.5)
	_bank["bad"] = _sweep(210.0, 130.0, 0.2, 0.5)
	_bank["whoosh"] = _noise(0.22, 0.16)
	_bank["clink"] = _bell(1568.0, 0.35, 0.28)
	_bank["bell"] = _bell(523.25, 0.5, 0.42)
	_bank["boom"] = _boom(0.75, 0.9)
	_bank["thud"] = _boom(0.3, 0.6)
	_bank["zap"] = _sweep(1900.0, 700.0, 0.09, 0.18)
	_bank["drill"] = _buzz(0.5, 0.2)
	_bank["siren"] = _siren(0.6, 0.22)
	_bank["win"] = _arp([523.25, 659.25, 783.99, 1046.5], 0.09, 0.9)


func play(id: String, pitch := 1.0, db := 0.0) -> void:
	if not Save.sound or not _bank.has(id):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _bank[id]
	p.pitch_scale = pitch
	p.volume_db = -6.0 + db
	p.play()


## A step up a pentatonic scale: good for combos and progress.
func note(step: int, db := 0.0) -> void:
	var s := clampi(step, 0, SCALE.size() - 1)
	play("bell", pow(2.0, SCALE[s] / 12.0), db)


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w


func _buf(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * RATE))
	return out


func _sweep(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var out := _buf(dur)
	var n := out.size()
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		ph += TAU * lerpf(f0, f1, k) / RATE
		out[i] = sin(ph) * amp * pow(1.0 - k, 2.0) * minf(1.0, i / 40.0)
	return _wav(out)


func _noise(dur: float, amp: float) -> AudioStreamWAV:
	var out := _buf(dur)
	var n := out.size()
	var lp := 0.0
	for i in n:
		var k := float(i) / n
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.12 + 0.2 * k)
		out[i] = lp * amp * sin(PI * k)
	return _wav(out)


## Low thump plus a tail of filtered noise.
func _boom(dur: float, amp: float) -> AudioStreamWAV:
	var out := _buf(dur)
	var n := out.size()
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var env := pow(1.0 - k, 2.6) * minf(1.0, i / 25.0)
		ph += TAU * lerpf(120.0, 34.0, sqrt(k)) / RATE
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.42, 0.04, sqrt(k)))
		out[i] = (sin(ph) * 0.75 + lp * 1.1) * env * amp
	return _wav(out)


func _buzz(dur: float, amp: float) -> AudioStreamWAV:
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = (fposmod(t * 95.0, 1.0) * 2.0 - 1.0) * amp * (0.6 + 0.4 * sin(t * 190.0)) * minf(1.0, (dur - t) * 12.0)
	return _wav(out)


func _siren(dur: float, amp: float) -> AudioStreamWAV:
	var out := _buf(dur)
	var ph := 0.0
	for i in out.size():
		var k := float(i) / out.size()
		ph += TAU * (520.0 + 300.0 * sin(k * PI)) / RATE
		out[i] = (sin(ph) + 0.3 * sin(ph * 2.0)) * amp * minf(1.0, minf(k, 1.0 - k) * 16.0)
	return _wav(out)


func _bell_samples(f: float, dur: float, amp: float) -> PackedFloat32Array:
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 7.0 / dur) * minf(1.0, i / 30.0)
		out[i] = env * amp * (sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t) * exp(-t * 9.0)
			+ 0.15 * sin(TAU * f * 3.01 * t) * exp(-t * 14.0))
	return out


func _bell(f: float, dur: float, amp: float) -> AudioStreamWAV:
	return _wav(_bell_samples(f, dur, amp))


func _arp(freqs: Array, step: float, dur: float) -> AudioStreamWAV:
	var out := _buf(dur)
	for k in freqs.size():
		var at := int(k * step * RATE)
		var b := _bell_samples(freqs[k], dur - k * step, 0.3)
		for i in mini(b.size(), out.size() - at):
			out[at + i] += b[i]
	return _wav(out)
