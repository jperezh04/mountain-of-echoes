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


## Voz robótica grave y ultra-definida estilo FNaF 2 ("S-A-V-E-T-H-E-M" / Síntesis Formántica Klatt/SAM).
## Utiliza un tren de pulsos glotales graves (F0 = 62 Hz -> 56 Hz) con reinicio de fase por período
## que excita 3 formantes vocales exactos (F1, F2, F3) + consonantes articuladas para que cada
## letra en inglés (T-R-A-I-T-O-R, L-I-A-R, G-U-I-L-T-Y) suene profunda, grave y nítida.
static func make_fnaf_8bit_letter_voice(letter: String) -> AudioStreamWAV:
	var ch := letter.to_upper().strip_edges()
	if ch.is_empty():
		ch = "T"
	ch = ch[0]

	var dur := 0.54
	var count := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)

	# Parámetros fonéticos de 3 formantes (F1, F2, F3 inicial y final) + ataque consonántico
	var f1_a := 450.0; var f1_b := 320.0
	var f2_a := 1800.0; var f2_b := 2200.0
	var f3_a := 2550.0; var f3_b := 2850.0
	var cons_dur_ratio := 0.0
	var cons_freq := 2600.0
	var cons_noise_amp := 0.0
	var cons_voiced := false

	match ch:
		"A": # /eɪ/ ("EY")
			f1_a = 520.0; f1_b = 290.0
			f2_a = 1860.0; f2_b = 2310.0
			f3_a = 2520.0; f3_b = 2940.0
		"E": # /iː/ ("EE")
			f1_a = 275.0; f1_b = 265.0
			f2_a = 2290.0; f2_b = 2340.0
			f3_a = 3010.0; f3_b = 3050.0
		"I": # /aɪ/ ("AY")
			f1_a = 750.0; f1_b = 290.0
			f2_a = 1180.0; f2_b = 2280.0
			f3_a = 2460.0; f3_b = 2920.0
		"O": # /oʊ/ ("OH-OO")
			f1_a = 490.0; f1_b = 310.0
			f2_a = 860.0; f2_b = 610.0
			f3_a = 2380.0; f3_b = 2240.0
		"U": # /juː/ ("Y-OO")
			f1_a = 285.0; f1_b = 300.0
			f2_a = 2240.0; f2_b = 630.0
			f3_a = 2880.0; f3_b = 2240.0
		"Y": # /waɪ/ ("W-AY")
			f1_a = 680.0; f1_b = 295.0
			f2_a = 1120.0; f2_b = 2260.0
			f3_a = 2420.0; f3_b = 2900.0
		"R": # /ɑːɹ/ ("AA-ER", caída característica de F3 en inglés)
			f1_a = 700.0; f1_b = 460.0
			f2_a = 1120.0; f2_b = 1340.0
			f3_a = 2420.0; f3_b = 1660.0
		"L": # /ɛl/ ("EH-UL")
			f1_a = 560.0; f1_b = 370.0
			f2_a = 1790.0; f2_b = 890.0
			f3_a = 2540.0; f3_b = 2580.0
		"M", "N": # /ɛm/, /ɛn/ ("EH-MM")
			f1_a = 550.0; f1_b = 280.0
			f2_a = 1760.0; f2_b = 960.0
			f3_a = 2500.0; f3_b = 2250.0
		"T": # /tiː/ ("T-EE")
			f1_a = 280.0; f1_b = 265.0; f2_a = 2260.0; f2_b = 2330.0; f3_a = 2980.0; f3_b = 3040.0
			cons_dur_ratio = 0.16; cons_freq = 3400.0; cons_noise_amp = 0.75; cons_voiced = false
		"D", "B": # /diː/, /biː/ ("D-EE", "B-EE")
			f1_a = 285.0; f1_b = 265.0; f2_a = 2240.0; f2_b = 2320.0; f3_a = 2950.0; f3_b = 3020.0
			cons_dur_ratio = 0.13; cons_freq = 1800.0; cons_noise_amp = 0.45; cons_voiced = true
		"G": # /dʒiː/ ("DJ-EE")
			f1_a = 290.0; f1_b = 265.0; f2_a = 2220.0; f2_b = 2320.0; f3_a = 2920.0; f3_b = 3020.0
			cons_dur_ratio = 0.19; cons_freq = 2300.0; cons_noise_amp = 0.65; cons_voiced = true
		"C", "S": # /siː/ ("SS-EE")
			f1_a = 285.0; f1_b = 265.0; f2_a = 2260.0; f2_b = 2330.0; f3_a = 2980.0; f3_b = 3040.0
			cons_dur_ratio = 0.22; cons_freq = 4400.0; cons_noise_amp = 0.68; cons_voiced = false
		"W": # /dʌbəljuː/ -> articulación grave "W-UU"
			f1_a = 340.0; f1_b = 295.0; f2_a = 720.0; f2_b = 610.0; f3_a = 2280.0; f3_b = 2220.0
			cons_dur_ratio = 0.12; cons_freq = 850.0; cons_noise_amp = 0.25; cons_voiced = true
		"K": # /keɪ/ ("K-EY")
			f1_a = 510.0; f1_b = 290.0; f2_a = 1850.0; f2_b = 2300.0; f3_a = 2520.0; f3_b = 2940.0
			cons_dur_ratio = 0.16; cons_freq = 1950.0; cons_noise_amp = 0.72; cons_voiced = false

	var lfsr := int(ch.unicode_at(0) * 251 + 97)
	var glottal_phase := 0.0

	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var prog := float(i) / float(count)

		# Envolvente firme con ataque definido y caída lenta sin clics
		var attack := clampf(prog / 0.05, 0.0, 1.0)
		var release := clampf((1.0 - prog) / 0.16, 0.0, 1.0)
		var env := attack * release

		# Fundamental aún más grave y lenta (56 Hz -> 50 Hz, voz robótica profunda y pausada)
		var f0 := lerpf(56.0, 50.0, prog)
		var period := 1.0 / f0
		glottal_phase += 1.0 / float(MIX_RATE)
		if glottal_phase >= period:
			glottal_phase -= period

		var sample := 0.0

		if prog < cons_dur_ratio and not cons_voiced:
			# Fase de ataque consonántico sordo ultra-definido (T, C, S, K)
			lfsr = (lfsr * 1103515245 + 12345) & 0x7fffffff
			var white := (float(lfsr % 2000) / 1000.0) - 1.0
			var c_prog := prog / maxf(cons_dur_ratio, 0.01)
			var c_env := sin(c_prog * PI)
			var band := sin(t * TAU * cons_freq) * white
			sample = band * cons_noise_amp * c_env
		else:
			# Progreso normalizado dentro del núcleo vocálico
			var v_prog := clampf((prog - cons_dur_ratio) / maxf(1.0 - cons_dur_ratio, 0.01), 0.0, 1.0)
			# Curva sigmoide suave para la transición de diptongos (A, I, O, R, L, U)
			var glide := smoothstep(0.12, 0.82, v_prog)
			var f1 := lerpf(f1_a, f1_b, glide)
			var f2 := lerpf(f2_a, f2_b, glide)
			var f3 := lerpf(f3_a, f3_b, glide)

			# Síntesis Pulsaret / FOF: cada pulso glotal excita los 3 formantes en fase coherente
			var glottal_decay := exp(-glottal_phase * 155.0)
			var chest_sub := sin(glottal_phase * TAU * f0) * 0.42 + (1.0 if glottal_phase < period * 0.35 else -0.5) * 0.24
			var formants := (
				sin(glottal_phase * TAU * f1) * 0.62
				+ sin(glottal_phase * TAU * f2) * 0.38
				+ sin(glottal_phase * TAU * f3) * 0.18
			) * glottal_decay

			sample = chest_sub + formants

			# Si es consonante sonora (D, G, B, W), añade fricción breve al inicio
			if prog < cons_dur_ratio and cons_voiced:
				lfsr = (lfsr * 1103515245 + 12345) & 0x7fffffff
				var white_v := (float(lfsr % 2000) / 1000.0) - 1.0
				sample += sin(t * TAU * cons_freq) * white_v * cons_noise_amp * (1.0 - prog / cons_dur_ratio)

		# Cuantización 8-bit nítida (16 escalones) + saturación suave para máxima definición
		var shaped: float = tanh(sample * 1.45) * env
		var crushed: float = floorf(shaped * 16.0) / 16.0
		buf[i] = clampf(crushed * 0.88, -0.96, 0.96)

	return _pack_pcm16(buf)


## Estática televisiva CRT corta estilo FNaF para la mini pausa previa al minijuego de muerte.
static func make_crt_static_burst(duration: float = 0.78) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lfsr := 0x4F2A1B
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var prog := float(i) / float(maxi(1, count))
		lfsr = (lfsr * 1103515245 + 12345) & 0x7fffffff
		var white := (float(lfsr % 2000) / 1000.0) - 1.0
		var hum := sin(t * TAU * 60.0) * 0.18 + sin(t * TAU * 180.0) * 0.08
		var burst_env := clampf(prog / 0.04, 0.0, 1.0) * clampf((1.0 - prog) / 0.14, 0.0, 1.0)
		var crackle := 1.0 if (int(floorf(float(i) / 180.0)) % 7) != 0 else 0.35
		var raw: float = (white * 0.52 * crackle + hum) * burst_env
		buf[i] = clampf(floorf(raw * 12.0) / 12.0, -0.85, 0.85)
	return _pack_pcm16(buf)

