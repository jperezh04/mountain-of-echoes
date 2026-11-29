class_name AbyssVoiceSynth
extends RefCounted
## Sintetizador procedural PCM 16-bit para las "mini voces" en la oscuridad (estilo Undertale / Celeste),
## acordes psicológicos de los Ecos de Rencor, campanas de eco y ambiente estilo Pueblo Lavanda.

const MIX_RATE := 22050


static func _pack_pcm16(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


## Timbre frío, rasposo y ligeramente disonante para los murmullos acusadores del pueblo.
static func make_village_blip(base_hz: float = 148.0) -> AudioStreamWAV:
	var dur := 0.068
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := sin((float(i) / float(count)) * PI) * exp(-t * 14.0)
		var vibrato := sin(t * TAU * 28.0) * 4.5
		var f1 := base_hz + vibrato
		var f2 := base_hz * 1.414 # Intervalo tritono inquietante (estilo Pueblo Lavanda)
		var sq := 1.0 if sin(t * TAU * f1) >= 0.0 else -1.0
		var sub := sin(t * TAU * f2) * 0.45 + sin(t * TAU * (f1 * 0.5)) * 0.35
		buf[i] = (sq * 0.22 + sub * 0.28) * env
	return _pack_pcm16(buf)


## Timbre cálido, melódico y sereno para la voz del hermano en la oscuridad.
static func make_brother_blip(base_hz: float = 278.0) -> AudioStreamWAV:
	var dur := 0.075
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := sin((float(i) / float(count)) * PI) * exp(-t * 9.5)
		var fundamental := sin(t * TAU * base_hz)
		var fifth := sin(t * TAU * base_hz * 1.498) * 0.38
		var octave := sin(t * TAU * base_hz * 2.0) * 0.16
		buf[i] = (fundamental * 0.34 + fifth + octave) * env * 0.72
	return _pack_pcm16(buf)


## Golpe psicológico grave (sin grito estridente) al activar un Ítem Trampa / Eco de Rencor.
static func make_rancor_chord() -> AudioStreamWAV:
	var dur := 0.62
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := minf(1.0, t * 45.0) * exp(-t * 4.2)
		var w1 := sin(t * TAU * 110.0) * 0.42
		var w2 := sin(t * TAU * 155.56) * 0.32 # Tritono sombrío
		var w3 := sin(t * TAU * 233.08 + sin(t * 24.0) * 0.6) * 0.22
		buf[i] = (w1 + w2 + w3) * env * 0.75
	return _pack_pcm16(buf)


## Campana / cristal resonante para distraer al algoritmo A* de la Sombra.
static func make_bell_chime() -> AudioStreamWAV:
	var dur := 0.78
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := minf(1.0, t * 80.0) * exp(-t * 4.8)
		var c1 := sin(t * TAU * 587.33) * 0.38
		var c2 := sin(t * TAU * 880.0) * 0.25
		var c3 := sin(t * TAU * 1244.5) * 0.14
		buf[i] = (c1 + c2 + c3) * env * 0.7
	return _pack_pcm16(buf)


## Ambiente en bucle estilo caja musical fantasmal (inspirado en Pueblo Lavanda + zumbido FNaF).
## El usuario puede reemplazarlo fácilmente en el nodo $Audio/Music desde el editor de Godot.
static func make_lavender_drone_loop() -> AudioStreamWAV:
	# 4 notas lentas misteriosas (C6 - G5 - B5 - F#5) de 1.2s cada una = 4.8s loop limpio
	var notes := [1046.5, 783.99, 987.77, 739.99]
	var note_dur := 1.2
	var total_dur := note_dur * notes.size()
	var count := int(MIX_RATE * total_dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var n_idx := mini(notes.size() - 1, int(t / note_dur))
		var local_t := t - float(n_idx) * note_dur
		var freq: float = notes[n_idx]
		# Envolvente suave de caja musical lejana en cueva
		var bell_env := minf(1.0, local_t * 30.0) * exp(-local_t * 2.9)
		var bell := (sin(local_t * TAU * freq) * 0.22 + sin(local_t * TAU * freq * 2.0) * 0.07) * bell_env
		# Zumbido grave continuo subterráneo (ciclo exacto para loop sin clic)
		var drone := sin(t * TAU * (55.0)) * 0.14 + sin(t * TAU * (82.5)) * 0.08
		var pulse := 0.8 + 0.2 * sin((t / total_dur) * TAU * 2.0)
		buf[i] = (bell + drone * pulse) * 0.55
	return _pack_pcm16(buf, true)


## Voz robótica 8-bit estilo FNaF 2 ("S-A-V-E-T-H-E-M" / Speak & Spell) que pronuncia
## el timbre formántico de cada letra en inglés al deletrear (T-R-A-I-T-O-R, L-I-A-R, etc.).
static func make_fnaf_8bit_letter_voice(letter: String) -> AudioStreamWAV:
	var ch := letter.to_upper().strip_edges()
	if ch.is_empty():
		ch = "T"
	ch = ch[0]

	var dur := 0.26
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)

	# Formantes vocales aproximados (F1Inicial, F1Final, F2Inicial, F2Final, RuidoConsonanteInicial)
	var f1_start := 440.0
	var f1_end := 340.0
	var f2_start := 1800.0
	var f2_end := 2100.0
	var plosive_noise := 0.0
	var carrier_hz := 78.0

	match ch:
		"A": # "EY"
			f1_start = 480.0; f1_end = 320.0; f2_start = 1850.0; f2_end = 2250.0
		"E": # "EE"
			f1_start = 290.0; f1_end = 270.0; f2_start = 2280.0; f2_end = 2320.0
		"I", "Y": # "AY"
			f1_start = 720.0; f1_end = 310.0; f2_start = 1180.0; f2_end = 2220.0
		"O": # "OH"
			f1_start = 460.0; f1_end = 330.0; f2_start = 820.0; f2_end = 640.0
		"U", "W": # "Y-OO"
			f1_start = 330.0; f1_end = 290.0; f2_start = 1950.0; f2_end = 720.0
		"R": # "AA-ER"
			f1_start = 620.0; f1_end = 420.0; f2_start = 1150.0; f2_end = 1340.0
		"L", "M", "N": # "EH-L/M/N"
			f1_start = 540.0; f1_end = 360.0; f2_start = 1720.0; f2_end = 980.0
		"T", "D", "C", "G", "P", "B": # Plosive + "EE"
			f1_start = 300.0; f1_end = 280.0; f2_start = 2180.0; f2_end = 2260.0
			plosive_noise = 0.55
		"S", "F", "H": # Fricative + "EH"
			f1_start = 520.0; f1_end = 480.0; f2_start = 1760.0; f2_end = 1650.0
			plosive_noise = 0.72
		_:
			f1_start = 420.0; f1_end = 350.0; f2_start = 1600.0; f2_end = 1900.0

	var lfsr := int(ch.unicode_at(0) * 193 + 71)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var prog := float(i) / float(count)
		var env := sin(prog * PI) * exp(-t * 4.2)

		# Portadora robótica grave tipo Atari / Speak & Spell
		var pitch_mod := carrier_hz + sin(t * TAU * 18.0) * 2.5
		var saw_carrier := 2.0 * fposmod(t * pitch_mod, 1.0) - 1.0
		var sq_carrier := 1.0 if sin(t * TAU * pitch_mod) >= 0.0 else -1.0

		# Barrido de los 2 formantes vocales
		var f1 := lerpf(f1_start, f1_end, prog)
		var f2 := lerpf(f2_start, f2_end, prog)
		var form1 := sin(t * TAU * f1) * 0.48
		var form2 := (1.0 if sin(t * TAU * f2) >= 0.0 else -1.0) * 0.24

		# Ataque consonántico ruidoso 8-bit en los primeros 42 ms
		var burst := 0.0
		if prog < 0.17 and plosive_noise > 0.0:
			lfsr = (lfsr * 1103515245 + 12345) & 0x7fffffff
			var n_val := (float(lfsr % 1000) / 500.0) - 1.0
			burst = n_val * plosive_noise * (1.0 - prog / 0.17)

		# Mezcla vocal robótica + bitcrush a niveles discretos de 8-bit
		var raw: float = ((sq_carrier * 0.32 + saw_carrier * 0.22) * (0.65 + form1) + form1 * 0.45 + form2 + burst) * env
		var crushed: float = floorf(raw * 10.0) / 10.0
		buf[i] = clampf(crushed * 0.78, -0.95, 0.95)

	return _pack_pcm16(buf)

