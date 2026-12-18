extends Node2D

const FIELD := Vector2(1280, 800)
const PLAYER_SPEED := 340.0
const ENEMY_SPEED := 118.0

var player := Vector2(640, 655)
var enemies: Array[Vector2] = []
var shots: Array[Dictionary] = []
var shards: Array[Vector2] = []
var score := 0
var lives := 3
var elapsed := 0.0
var spawn_clock := 0.0
var fire_clock := 0.0
var invulnerable := 0.0
var ended := false
var best := 0

func _ready() -> void:
	best = int(ConfigFile.new().get_value("game", "best", 0))
	set_process(true)

func _process(delta: float) -> void:
	if ended:
		if Input.is_action_just_pressed("ui_accept") or Input.is_key_pressed(KEY_R):
			_reset_game()
		queue_redraw()
		return

	elapsed += delta
	spawn_clock += delta
	fire_clock -= delta
	invulnerable = maxf(0.0, invulnerable - delta)
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.y += 1
	if move.length_squared() > 0: player += move.normalized() * PLAYER_SPEED * delta
	player.x = clampf(player.x, 30, FIELD.x - 30)
	player.y = clampf(player.y, 100, FIELD.y - 35)
	if fire_clock <= 0:
		shots.append({"pos": player + Vector2(0, -24), "vel": Vector2(0, -560)})
		fire_clock = 0.22

	if spawn_clock > maxf(0.38, 1.1 - elapsed * 0.012):
		spawn_clock = 0
		enemies.append(Vector2(randf_range(38, FIELD.x - 38), -30))
	for i in range(enemies.size() - 1, -1, -1):
		enemies[i].y += (ENEMY_SPEED + minf(elapsed * 2.0, 100)) * delta
		if enemies[i].y > FIELD.y + 40:
			enemies.remove_at(i)
			lives -= 1
			if lives <= 0: _end_game()
	for i in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[i]
		shot.pos += shot.vel * delta
		shots[i] = shot
		if shot.pos.y < -20: shots.remove_at(i)
	for i in range(shards.size() - 1, -1, -1):
		shards[i].y += 170 * delta
		if shards[i].y > FIELD.y + 20: shards.remove_at(i)

	for si in range(shots.size() - 1, -1, -1):
		var hit := false
		for ei in range(enemies.size() - 1, -1, -1):
			if shots[si].pos.distance_to(enemies[ei]) < 27:
				shards.append(enemies[ei])
				enemies.remove_at(ei)
				shots.remove_at(si)
				score += 10
				hit = true
				break
		if hit: continue
	for i in range(enemies.size() - 1, -1, -1):
		if invulnerable <= 0 and enemies[i].distance_to(player) < 34:
			enemies.remove_at(i)
			lives -= 1
			invulnerable = 1.0
			if lives <= 0: _end_game()
			break
	for i in range(shards.size() - 1, -1, -1):
		if shards[i].distance_to(player) < 28:
			shards.remove_at(i)
			score += 25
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
	for p in shots:
		draw_circle(p.pos, 5, Color("71f9ff"))
		draw_line(p.pos + Vector2(0, 7), p.pos + Vector2(0, 23), Color(0.3, 0.9, 1, 0.55), 3)
	for e in enemies: _draw_enemy(e)
	for s in shards:
		draw_colored_polygon(PackedVector2Array([s + Vector2(0, -9), s + Vector2(7, 0), s + Vector2(0, 9), s + Vector2(-7, 0)]), Color("ffd166"))
	if invulnerable <= 0 or int(elapsed * 12) % 2 == 0: _draw_player(player)
	if ended:
		draw_rect(Rect2(0, 0, FIELD.x, FIELD.y), Color(0.01, 0.02, 0.06, 0.76))
		draw_string(ThemeDB.fallback_font, Vector2(0, 335), "SIGNAL LOST", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 42, Color("ff7188"))
		draw_string(ThemeDB.fallback_font, Vector2(0, 390), "SCORE  %06d     BEST  %06d" % [score, best], HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 18, Color("eaf4ff"))
		draw_string(ThemeDB.fallback_font, Vector2(0, 450), "PRESS R OR ENTER TO FLY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 15, Color("62deea"))

func _draw_player(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -25), p + Vector2(21, 17), p + Vector2(0, 9), p + Vector2(-21, 17)]), Color("63d9e8"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -13), p + Vector2(7, 10), p + Vector2(-7, 10)]), Color("f1fbff"))
	draw_circle(p + Vector2(0, 3), 4, Color("ffd166"))

func _draw_enemy(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, 23), p + Vector2(23, -10), p + Vector2(10, -5), p + Vector2(0, -19), p + Vector2(-10, -5), p + Vector2(-23, -10)]), Color("f15b70"))
	draw_circle(p + Vector2(0, 3), 5, Color("ffb0a4"))

func _end_game() -> void:
	ended = true
	best = maxi(best, score)
	var cfg := ConfigFile.new()
	cfg.set_value("game", "best", best)
	cfg.save("user://batwing.cfg")

func _reset_game() -> void:
	player = Vector2(640, 655)
	enemies.clear()
	shots.clear()
	shards.clear()
	score = 0
	lives = 3
	elapsed = 0
	spawn_clock = 0
	fire_clock = 0
	invulnerable = 0
	ended = false
