extends Node2D

# Fixed gameplay coordinates: window resolution changes presentation, not game difficulty.
const BASE_FIELD := Vector2(1280, 720)
var FIELD := BASE_FIELD
const PLAYER_SPEED := 340.0
const ENEMY_SPEED := 118.0

var player := Vector2(640, 575)
var enemies: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var shards: Array[Vector2] = []
var emeralds: Array[Vector2] = []
var powerups: Array[Vector2] = []
var shield_orbs: Array[Vector2] = []
var nova_pickups: Array[Vector2] = []
var score := 0
var lives := 3
var elapsed := 0.0
var spawn_clock := 0.0
var fire_clock := 0.0
var invulnerable := 0.0
var ended := false
var best := 0
var screen := "menu"
var resolutions := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768), Vector2i(1440, 900), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2560, 1440), Vector2i(3840, 2160)]
var selected_resolution := 7
var seeker_time_left := 0.0
var shot_count := 0
var shield_active := false
var orb_spawn_clock := 0.0
var next_orb_spawn := 12.0
var nova_time_left := 0.0
var nova_cooldown := 0.0

# Menu coordinates are in the fixed gameplay space; Godot scales them with the window.
func _ui_scale() -> float:
	return 1.0

func _ready() -> void:
	best = int(ConfigFile.new().get_value("game", "best", 0))
	var current_size := DisplayServer.window_get_size()
	for i in range(resolutions.size()):
		if resolutions[i] == current_size: selected_resolution = i
	get_window().content_scale_size = Vector2i(BASE_FIELD)
	set_process(true)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		var center := FIELD.x * 0.5
		var center_y := FIELD.y * 0.5
		var ui_scale := _ui_scale()
		if screen == "menu":
			if absf(p.x - center) < 180 * ui_scale and absf(p.y - (center_y + 20 * ui_scale)) < 28 * ui_scale:
				_reset_game()
				screen = "playing"
			elif absf(p.x - center) < 180 * ui_scale and absf(p.y - (center_y + 90 * ui_scale)) < 28 * ui_scale:
				screen = "settings"
		elif screen == "settings":
			if absf(p.x - center) < 240 * ui_scale and absf(p.y - (center_y - 8 * ui_scale)) < 30 * ui_scale:
				selected_resolution = (selected_resolution + 1) % resolutions.size()
			elif absf(p.x - center) < 200 * ui_scale and absf(p.y - (center_y + 65 * ui_scale)) < 28 * ui_scale:
				_apply_resolution()
			elif absf(p.x - center) < 180 * ui_scale and absf(p.y - (center_y + 135 * ui_scale)) < 28 * ui_scale:
				screen = "menu"
		queue_redraw()

func _apply_resolution() -> void:
	var size: Vector2i = resolutions[selected_resolution]
	get_window().size = size
	# Keep the same virtual playfield at every output resolution to preserve balance.
	get_window().content_scale_size = Vector2i(BASE_FIELD)
	FIELD = BASE_FIELD
	player = Vector2(FIELD.x * 0.5, FIELD.y - 145)

func _process(delta: float) -> void:
	if screen != "playing":
		queue_redraw()
		return
	if ended:
		if Input.is_action_just_pressed("ui_accept") or Input.is_key_pressed(KEY_R):
			_reset_game()
			screen = "playing"
		queue_redraw()
		return

	elapsed += delta
	spawn_clock += delta
	fire_clock -= delta
	invulnerable = maxf(0.0, invulnerable - delta)
	seeker_time_left = maxf(0.0, seeker_time_left - delta)
	nova_time_left = maxf(0.0, nova_time_left - delta)
	nova_cooldown -= delta
	if nova_time_left > 0 and nova_cooldown <= 0:
		_fire_nova()
		nova_cooldown = 2.5
	orb_spawn_clock += delta
	if orb_spawn_clock >= next_orb_spawn and shield_orbs.is_empty():
		# Spawn an occasional shield orb near the top of the playfield.
		shield_orbs.append(Vector2(randf_range(50, FIELD.x - 50), -20))
		orb_spawn_clock = 0.0
		next_orb_spawn = randf_range(12.0, 20.0)
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.y += 1
	if move.length_squared() > 0: player += move.normalized() * PLAYER_SPEED * delta
	player.x = clampf(player.x, 30, FIELD.x - 30)
	player.y = clampf(player.y, 100, FIELD.y - 35)
	if fire_clock <= 0:
		shot_count += 1
		var is_seeker := seeker_time_left > 0 and shot_count % 4 == 0
		shots.append({"pos": player + Vector2(0, -24), "vel": Vector2(0, -560), "seeker": is_seeker})
		fire_clock = 0.22

	if spawn_clock > maxf(0.38, 1.1 - elapsed * 0.012):
		spawn_clock = 0
		# Purple ships weave; emerald carriers remain a little faster than standard ships.
		var roll := randf()
		var enemy_type := "star" if roll < 0.08 else ("purple" if roll < 0.20 else ("emerald" if roll < 0.38 else "normal"))
		var spawn_x := randf_range(38, FIELD.x - 38)
		enemies.append({"pos": Vector2(spawn_x, -30), "type": enemy_type, "phase": randf_range(0, TAU), "origin_x": spawn_x})
	for i in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[i]
		var speed_multiplier := 1.35 if enemy.type == "emerald" else 1.0
		enemy.pos.y += (ENEMY_SPEED * speed_multiplier + minf(elapsed * 2.0, 100)) * delta
		if enemy.type == "purple":
			enemy.pos.x = clampf(enemy.origin_x + sin(elapsed * 2.4 + enemy.phase) * 150, 30, FIELD.x - 30)
		elif enemy.type == "star":
			# The star ship makes a tight, quick wiggle while continuing downward.
			enemy.pos.x = clampf(enemy.origin_x + sin(elapsed * 5.0 + enemy.phase) * 55, 30, FIELD.x - 30)
		enemies[i] = enemy
		if enemy.pos.y > FIELD.y + 40:
			# Enemies that escape the playfield no longer damage the player's hull.
			enemies.remove_at(i)
	for i in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[i]
		if shot.seeker and not enemies.is_empty():
			# Retarget each frame so seeker missiles keep tracking the nearest live enemy.
			var target: Vector2 = enemies[0].pos
			var nearest_distance: float = shot.pos.distance_squared_to(target)
			for enemy in enemies:
				var distance: float = shot.pos.distance_squared_to(enemy.pos)
				if distance < nearest_distance:
					nearest_distance = distance
					target = enemy.pos
			shot.vel = shot.pos.direction_to(target) * 680.0
		shot.pos += shot.vel * delta
		shots[i] = shot
		if shot.pos.y < -20 or shot.pos.y > FIELD.y + 20 or shot.pos.x < -20 or shot.pos.x > FIELD.x + 20:
			shots.remove_at(i)
	for i in range(shards.size() - 1, -1, -1):
		shards[i].y += 170 * delta
		if shards[i].y > FIELD.y + 20: shards.remove_at(i)
	for i in range(emeralds.size() - 1, -1, -1):
		emeralds[i].y += 170 * delta
		if emeralds[i].y > FIELD.y + 20: emeralds.remove_at(i)
	for i in range(powerups.size() - 1, -1, -1):
		powerups[i].y += 150 * delta
		if powerups[i].y > FIELD.y + 20: powerups.remove_at(i)
	for i in range(shield_orbs.size() - 1, -1, -1):
		shield_orbs[i].y += 135 * delta
		if shield_orbs[i].y > FIELD.y + 20: shield_orbs.remove_at(i)
	for i in range(nova_pickups.size() - 1, -1, -1):
		nova_pickups[i].y += 150 * delta
		if nova_pickups[i].y > FIELD.y + 20: nova_pickups.remove_at(i)

	for si in range(shots.size() - 1, -1, -1):
		var hit := false
		for ei in range(enemies.size() - 1, -1, -1):
			var enemy: Dictionary = enemies[ei]
			if shots[si].pos.distance_to(enemy.pos) < 27:
				if enemy.type == "emerald":
					emeralds.append(enemy.pos)
				elif enemy.type == "purple":
					powerups.append(enemy.pos)
				elif enemy.type == "star":
					nova_pickups.append(enemy.pos)
				else:
					shards.append(enemy.pos)
				enemies.remove_at(ei)
				shots.remove_at(si)
				score += 10
				hit = true
				break
		if hit: continue
	for i in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[i]
		if invulnerable <= 0 and enemy.pos.distance_to(player) < 34:
			enemies.remove_at(i)
			if shield_active:
				# The phase shield is consumed by the first collision and protects the hull.
				shield_active = false
			else:
				lives -= 1
				invulnerable = 1.0
				if lives <= 0: _end_game()
			break
	for i in range(shards.size() - 1, -1, -1):
		if shards[i].distance_to(player) < 28:
			shards.remove_at(i)
			score += 25
	for i in range(emeralds.size() - 1, -1, -1):
		if emeralds[i].distance_to(player) < 28:
			emeralds.remove_at(i)
			score += 100
	for i in range(powerups.size() - 1, -1, -1):
		if powerups[i].distance_to(player) < 30:
			powerups.remove_at(i)
			seeker_time_left = 10.0
			shot_count = 0
	for i in range(shield_orbs.size() - 1, -1, -1):
		if shield_orbs[i].distance_to(player) < 32:
			shield_orbs.remove_at(i)
			shield_active = true
	for i in range(nova_pickups.size() - 1, -1, -1):
		if nova_pickups[i].distance_to(player) < 30:
			nova_pickups.remove_at(i)
			nova_time_left = 10.0
			nova_cooldown = 0.0
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, FIELD), Color("08111f"))
	for i in range(64):
		var x := fposmod(i * 173.0 + elapsed * (18 + i % 5 * 8), FIELD.x)
		var y := fposmod(i * 97.0 + elapsed * (42 + i % 7 * 9), FIELD.y)
		draw_circle(Vector2(x, y), 1.2 if i % 4 else 2.0, Color(0.48, 0.72, 0.9, 0.36))
	draw_rect(Rect2(0, 0, FIELD.x, 76), Color(0.03, 0.07, 0.13, 0.94))
	draw_line(Vector2(0, 76), Vector2(FIELD.x, 76), Color("35c6d5"), 2)
	draw_string(ThemeDB.fallback_font, Vector2(28, 34), "BATWING // DEEP SPACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("62deea"))
	draw_string(ThemeDB.fallback_font, Vector2(28, 59), "WASD / ARROWS  •  AUTO-FIRE  •  COLLECT THE SHARDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("91aabe"))
	draw_string(ThemeDB.fallback_font, Vector2(980, 37), "SCORE  %06d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("f4f7ff"))
	draw_string(ThemeDB.fallback_font, Vector2(980, 60), "HULL  " + "◆ ".repeat(lives).strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ff7188"))
	for shot in shots:
		var shot_color := Color("ffd84a") if shot.get("nova", false) else Color("71f9ff")
		draw_circle(shot.pos, 5, shot_color)
		draw_line(shot.pos - shot.vel.normalized() * 7, shot.pos - shot.vel.normalized() * 23, shot_color * Color(1, 1, 1, 0.55), 3)
	for enemy in enemies:
		if enemy.type == "emerald": _draw_emerald_enemy(enemy.pos)
		elif enemy.type == "purple": _draw_purple_enemy(enemy.pos)
		elif enemy.type == "star": _draw_star_enemy(enemy.pos)
		else: _draw_enemy(enemy.pos)
	for s in shards:
		draw_colored_polygon(PackedVector2Array([s + Vector2(0, -9), s + Vector2(7, 0), s + Vector2(0, 9), s + Vector2(-7, 0)]), Color("ffd166"))
	for e in emeralds:
		draw_colored_polygon(PackedVector2Array([e + Vector2(0, -12), e + Vector2(9, 0), e + Vector2(0, 12), e + Vector2(-9, 0)]), Color("43e08b"))
		draw_circle(e, 3, Color("d4ffe7"))
	for p in powerups:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(10, -5), p + Vector2(10, 5), p + Vector2(0, 12), p + Vector2(-10, 5), p + Vector2(-10, -5)]), Color("c77dff"))
		draw_string(ThemeDB.fallback_font, p + Vector2(-4, 5), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
	if seeker_time_left > 0:
		draw_string(ThemeDB.fallback_font, Vector2(28, 96), "SEEKER READY  •  %.1fs" % seeker_time_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("c77dff"))
	for orb in shield_orbs:
		# Layered translucent circles make the falling shield pickup glow.
		draw_circle(orb, 15, Color(0.2, 0.65, 1.0, 0.18))
		draw_circle(orb, 9, Color(0.35, 0.8, 1.0, 0.48))
		draw_circle(orb, 4, Color("e1f8ff"))
	for pickup in nova_pickups:
		_draw_star(pickup, 14, Color("ffd84a"))
	if nova_time_left > 0:
		draw_string(ThemeDB.fallback_font, Vector2(28, 116), "NOVA ACTIVE  •  %.1fs" % nova_time_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffd84a"))
	if shield_active:
		# A blue ring remains visible around the ship until it absorbs one collision.
		draw_arc(player, 38, 0, TAU, 48, Color(0.25, 0.72, 1.0, 0.9), 4.0)
	if invulnerable <= 0 or int(elapsed * 12) % 2 == 0: _draw_player(player)
	if ended:
		draw_rect(Rect2(0, 0, FIELD.x, FIELD.y), Color(0.01, 0.02, 0.06, 0.76))
		draw_string(ThemeDB.fallback_font, Vector2(0, 335), "SIGNAL LOST", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 42, Color("ff7188"))
		draw_string(ThemeDB.fallback_font, Vector2(0, 390), "SCORE  %06d     BEST  %06d" % [score, best], HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 18, Color("eaf4ff"))
		draw_string(ThemeDB.fallback_font, Vector2(0, 450), "PRESS R OR ENTER TO FLY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 15, Color("62deea"))
	if screen != "playing":
		# Scale menu layout together so text stays readable at every selected resolution.
		var ui_scale := _ui_scale()
		var title_size := roundi(52 * ui_scale)
		var button_size := roundi(22 * ui_scale)
		draw_rect(Rect2(0, 0, FIELD.x, FIELD.y), Color(0.01, 0.025, 0.06, 0.92))
		draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 - 105 * ui_scale), "BATWING", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, title_size, Color("62deea"))
		if screen == "menu":
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 30 * ui_scale), "START", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, button_size, Color("f4f7ff"))
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 100 * ui_scale), "SETTINGS", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(20 * ui_scale), Color("91aabe"))
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 175 * ui_scale), "CLICK AN OPTION", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(13 * ui_scale), Color("607d91"))
		else:
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 - 25 * ui_scale), "SETTINGS", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(25 * ui_scale), Color("f4f7ff"))
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 1 * ui_scale), "RESOLUTION   %d x %d   (click to change)" % [resolutions[selected_resolution].x, resolutions[selected_resolution].y], HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(17 * ui_scale), Color("62deea"))
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 75 * ui_scale), "APPLY", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(19 * ui_scale), Color("f4f7ff"))
			draw_string(ThemeDB.fallback_font, Vector2(0, FIELD.y * 0.5 + 145 * ui_scale), "BACK", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, roundi(17 * ui_scale), Color("91aabe"))

func _draw_player(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -25), p + Vector2(21, 17), p + Vector2(0, 9), p + Vector2(-21, 17)]), Color("63d9e8"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -13), p + Vector2(7, 10), p + Vector2(-7, 10)]), Color("f1fbff"))
	draw_circle(p + Vector2(0, 3), 4, Color("ffd166"))

func _draw_enemy(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, 23), p + Vector2(23, -10), p + Vector2(10, -5), p + Vector2(0, -19), p + Vector2(-10, -5), p + Vector2(-23, -10)]), Color("f15b70"))
	draw_circle(p + Vector2(0, 3), 5, Color("ffb0a4"))

func _draw_emerald_enemy(p: Vector2) -> void:
	# Green crescent styling distinguishes the faster emerald carrier at a glance.
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, 25), p + Vector2(25, -11), p + Vector2(11, -6), p + Vector2(0, -21), p + Vector2(-11, -6), p + Vector2(-25, -11)]), Color("42d98b"))
	draw_circle(p + Vector2(0, 3), 6, Color("c2ffe0"))

func _draw_purple_enemy(p: Vector2) -> void:
	# The purple color and broad wings distinguish the weaving powerup carrier.
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, 23), p + Vector2(27, -8), p + Vector2(12, -4), p + Vector2(0, -20), p + Vector2(-12, -4), p + Vector2(-27, -8)]), Color("a855f7"))
	draw_circle(p + Vector2(0, 3), 6, Color("ead4ff"))

func _draw_star_enemy(p: Vector2) -> void:
	_draw_star(p, 25, Color("ffd84a"))
	draw_circle(p, 5, Color("fff6bb"))

func _draw_star(p: Vector2, radius: float, color: Color) -> void:
	# Build a five-point star used by both the yellow enemy and its pickup.
	var points := PackedVector2Array()
	for i in range(10):
		var angle := -PI * 0.5 + i * PI / 5.0
		var point_radius := radius if i % 2 == 0 else radius * 0.45
		points.append(p + Vector2(cos(angle), sin(angle)) * point_radius)
	draw_colored_polygon(points, color)

func _fire_nova() -> void:
	# Radial bullets share the standard enemy hit logic, so each one deals regular damage.
	const NOVA_BULLET_COUNT := 16
	for i in range(NOVA_BULLET_COUNT):
		var angle := TAU * float(i) / NOVA_BULLET_COUNT
		var direction := Vector2(cos(angle), sin(angle))
		shots.append({"pos": player + direction * 28.0, "vel": direction * 420.0, "seeker": false, "nova": true})

func _end_game() -> void:
	ended = true
	best = maxi(best, score)
	var cfg := ConfigFile.new()
	cfg.set_value("game", "best", best)
	cfg.save("user://batwing.cfg")

func _reset_game() -> void:
	player = Vector2(FIELD.x * 0.5, FIELD.y - 145)
	enemies.clear()
	shots.clear()
	shards.clear()
	emeralds.clear()
	powerups.clear()
	shield_orbs.clear()
	score = 0
	lives = 3
	elapsed = 0
	spawn_clock = 0
	fire_clock = 0
	invulnerable = 0
	seeker_time_left = 0
	shot_count = 0
	shield_active = false
	orb_spawn_clock = 0.0
	next_orb_spawn = randf_range(12.0, 20.0)
	nova_time_left = 0.0
	nova_cooldown = 0.0
	nova_pickups.clear()
	ended = false
