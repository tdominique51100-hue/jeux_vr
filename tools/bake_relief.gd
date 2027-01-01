extends SceneTree
## Calcule le relief du circuit : godot --headless --path . -s tools/bake_relief.gd
func _initialize() -> void:
	var t := Track.new()
	var n := t.pts.size()
	var alt := PackedFloat32Array()
	var bank := PackedFloat32Array()
	for i in n:
		alt.append(Relief.altitude(float(i) / n))
		# dévers : la piste penche vers l'intérieur du virage, 5 % au plus, plate dans la ligne des stands
		var c := 0.0
		for k in range(-4, 5): c += t.curvature(posmod(i + k, n)) / 9.0
		bank.append(clampf(c * 2.4, -0.05, 0.05) * (0.0 if i < 30 or i > n - 12 else 1.0))
	var hill := FastNoiseLite.new()
	hill.seed = 21; hill.frequency = 0.0045; hill.fractal_octaves = 3
	var out := PackedFloat32Array()
	out.resize(Relief.NX * Relief.NZ)
	for j in Relief.NZ:
		for i in Relief.NX:
			var p := Vector2(-(Relief.X0 + i * Relief.STEP), Relief.Z0 + j * Relief.STEP)
			var sw := 0.0; var sh := 0.0; var best := INF
			for k in n:
				var d2 := p.distance_squared_to(t.pts[k])
				best = minf(best, d2)
				if d2 > 90000.0: continue
				var w := 1.0 / pow(d2 + 6.0, 2.0)
				sw += w; sh += w * (alt[k] - clampf(t.dirs[k].cross(p - t.pts[k]), -9.0, 9.0) * bank[k])
			var d := sqrt(best)
			var y := sh / sw if sw > 0.0 else 0.0
			# collines autour, plates au pied des glissières et derrière la tribune, nulles au bord de la grille
			var far := smoothstep(24.0, 130.0, d)
			var stand := smoothstep(36.0, 80.0, absf(p.y)) if p.x > -70.0 and p.x < 180.0 else 1.0
			y += far * stand * (7.0 + 15.0 * hill.get_noise_2d(p.x, p.y))
			var edge := minf(minf(i, Relief.NX - 1 - i), minf(j, Relief.NZ - 1 - j)) * Relief.STEP
			out[j * Relief.NX + i] = y * smoothstep(0.0, 75.0, edge)
	var im := Image.create_from_data(Relief.NX, Relief.NZ, false, Image.FORMAT_RF, out.to_byte_array())
	print(error_string(ResourceSaver.save(im, Relief.FILE, ResourceSaver.FLAG_COMPRESS)))
	Relief.on = true
	var lo := INF; var hi := -INF; var sl := 0.0
	for i in n:
		var q := Relief.h(t.pts[i]); lo = minf(lo, q); hi = maxf(hi, q)
		sl = maxf(sl, absf(q - Relief.h(t.pts[(i + 1) % n])) / Track.STEP)
	print("longueur %d m, altitude %.1f à %.1f m, pente maximale %.1f %%" % [t.length, lo, hi, sl * 100.0])
	quit()
