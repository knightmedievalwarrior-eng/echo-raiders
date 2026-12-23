extends Control

# ECHO RAIDERS - lightweight procedural vertical slice
# The gameplay is intentionally self-contained so placeholder art can be replaced later.

const WORLD_SIZE := Vector2(1280.0, 720.0)
const GROUND_Y := 610.0
const PLAYER_SIZE := Vector2(42.0, 62.0)
var FONT: Font = ThemeDB.fallback_font

const CYAN := Color("00e6d6")
const CYAN_SOFT := Color("6ffcf2")
const ORANGE := Color("ff6a2a")
const RED := Color("ff4040")
const GREEN := Color("40ff40")
const PURPLE := Color("b66cff")
const INK := Color("0b0f1a")
const PANEL := Color("111a2a")
const TEXT := Color("cfeef0")
const MUTED := Color("7d9aa8")

const WEAPON_NAMES := ["MACHINE GUN", "PULSE RIFLE", "DATA BLASTER"]
const WEAPON_DAMAGE := [18.0, 42.0, 11.0]
const WEAPON_COOLDOWN := [0.14, 0.42, 0.24]
const WEAPON_SPEED := [920.0, 1150.0, 820.0]

var mode := "title"
var player: Dictionary = {}
var enemies: Array[Dictionary] = []
var bullets: Array[Dictionary] = []
var enemy_bullets: Array[Dictionary] = []
var boss: Dictionary = {}
var puzzle: Dictionary = {}

var wave := 1
var wave_target := 5
var wave_spawned := 0
var wave_kills := 0
var score := 0
var echoes := 0
var total_kills := 0
var kills_since_puzzle := 0
var puzzle_interval := 6
var spawn_timer := 0.0
var boss_warning_timer := 0.0
var message := ""
var message_timer := 0.0
var aim_target := Vector2(900.0, 360.0)
var fire_held := false
var touch_mode := false
var touch_left := false
var touch_right := false
var touch_jump := false
var touch_fire := false
var touch_bomb := false
var previous_jump := false
var previous_bomb := false
var rng := RandomNumberGenerator.new()

var start_button := Rect2(480.0, 330.0, 320.0, 64.0)
var restart_button := Rect2(480.0, 480.0, 320.0, 64.0)
var puzzle_option_rects: Array[Rect2] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rng.randomize()
	_reset_run()
	mode = "title"
	queue_redraw()

func _process(delta: float) -> void:
	if message_timer > 0.0:
		message_timer -= delta
	if mode == "playing":
		_update_play(delta)
	elif mode == "boss_warning":
		boss_warning_timer -= delta
		if boss_warning_timer <= 0.0:
			_spawn_boss()
	elif mode == "puzzle":
		_update_puzzle(delta)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim_target = _to_world(event.position)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event.keycode)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _to_world(event.position)
		if event.pressed:
			touch_mode = false
			if mode == "title" and start_button.has_point(point):
				_start_run()
			elif mode == "game_over" and restart_button.has_point(point):
				_start_run()
			elif mode == "puzzle":
				_answer_puzzle_at(point)
			elif mode == "playing":
				fire_held = true
		else:
			fire_held = false
		return
	if event is InputEventScreenTouch:
		touch_mode = true
		if event.pressed:
			_handle_touch(_to_world(event.position), true)
		else:
			touch_left = false
			touch_right = false
			touch_jump = false
			touch_fire = false
			touch_bomb = false
		return
	if event is InputEventScreenDrag:
		touch_mode = true
		_handle_touch(_to_world(event.position), true)

func _handle_key(keycode: Key) -> void:
	if keycode == KEY_ESCAPE:
		if mode == "playing":
			mode = "paused"
			fire_held = false
		elif mode == "paused":
			mode = "playing"
		return
	if mode == "title" and keycode == KEY_ENTER:
		_start_run()
		return
	if mode == "game_over" and keycode == KEY_ENTER:
		mode = "title"
		return
	if mode == "paused" and keycode == KEY_ENTER:
		mode = "playing"
		return
	if mode == "puzzle":
		if keycode == KEY_1:
			_answer_puzzle(0)
		elif keycode == KEY_2:
			_answer_puzzle(1)
		elif keycode == KEY_3:
			_answer_puzzle(2)
		return
	if mode != "playing":
		return
	if keycode == KEY_1:
		_set_weapon(0)
	elif keycode == KEY_2:
		_set_weapon(1)
	elif keycode == KEY_3:
		_set_weapon(2)
	elif keycode == KEY_R:
		_begin_reload()
	elif keycode == KEY_F:
		_use_code_bomb()

func _handle_touch(point: Vector2, pressed: bool) -> void:
	if mode == "title" and start_button.has_point(point):
		_start_run()
		return
	if mode == "game_over" and restart_button.has_point(point):
		_start_run()
		return
	if mode == "puzzle":
		_answer_puzzle_at(point)
		return
	if mode != "playing":
		return
	var jump_rect := Rect2(1000.0, 600.0, 110.0, 82.0)
	var fire_rect := Rect2(1120.0, 600.0, 130.0, 82.0)
	var bomb_rect := Rect2(850.0, 600.0, 130.0, 82.0)
	if jump_rect.has_point(point):
		touch_jump = pressed
	elif fire_rect.has_point(point):
		touch_fire = pressed
	elif bomb_rect.has_point(point):
		touch_bomb = pressed
	elif point.x < 310.0:
		touch_left = point.x < 155.0
		touch_right = point.x >= 155.0

func _to_world(point: Vector2) -> Vector2:
	var viewport_size := size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return point
	return Vector2(point.x * WORLD_SIZE.x / viewport_size.x, point.y * WORLD_SIZE.y / viewport_size.y)

func _reset_run() -> void:
	player = {
		"pos": Vector2(180.0, GROUND_Y - PLAYER_SIZE.y),
		"vel": Vector2.ZERO,
		"hp": 100.0,
		"max_hp": 100.0,
		"ammo": 30,
		"max_ammo": 30,
		"reload_timer": 0.0,
		"fire_timer": 0.0,
		"hurt_timer": 0.0,
		"bomb_timer": 0.0,
		"facing": 1.0,
		"weapon": 0,
		"buff_timer": 0.0,
		"buff_kind": ""
	}
	enemies.clear()
	bullets.clear()
	enemy_bullets.clear()
	boss.clear()
	puzzle.clear()
	wave = 1
	wave_target = 5
	wave_spawned = 0
	wave_kills = 0
	score = 0
	echoes = 0
	total_kills = 0
	kills_since_puzzle = 0
	spawn_timer = 0.4
	message = ""
	message_timer = 0.0
	fire_held = false
	previous_jump = false
	previous_bomb = false

func _start_run() -> void:
	_reset_run()
	mode = "playing"
	_set_message("WAVE 01 // KEEP THE CORE ALIVE", 2.5)

func _update_play(delta: float) -> void:
	_update_player(delta)
	_update_bullets(delta)
	_update_enemy_bullets(delta)
	_update_enemies(delta)
	_update_boss(delta)
	_update_spawn(delta)
	_check_wave_clear()
	if mode != "playing":
		return
	if kills_since_puzzle >= puzzle_interval and enemies.size() > 0 and boss.is_empty():
		_start_puzzle()

func _update_player(delta: float) -> void:
	var pos: Vector2 = player["pos"]
	var vel: Vector2 = player["vel"]
	var move_axis := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or touch_left:
		move_axis -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or touch_right:
		move_axis += 1.0
	vel.x = move_toward(vel.x, move_axis * 360.0, 2200.0 * delta)
	if move_axis != 0.0:
		player["facing"] = signf(move_axis)
	var jump_now := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_W) or touch_jump
	if jump_now and not previous_jump and pos.y >= GROUND_Y - PLAYER_SIZE.y - 1.0:
		vel.y = -620.0
	previous_jump = jump_now
	vel.y += 1550.0 * delta
	pos += vel * delta
	pos.x = clampf(pos.x, 44.0, WORLD_SIZE.x - 44.0 - PLAYER_SIZE.x)
	if pos.y >= GROUND_Y - PLAYER_SIZE.y:
		pos.y = GROUND_Y - PLAYER_SIZE.y
		vel.y = 0.0
	player["pos"] = pos
	player["vel"] = vel
	player["hurt_timer"] = maxf(0.0, float(player["hurt_timer"]) - delta)
	player["fire_timer"] = maxf(0.0, float(player["fire_timer"]) - delta)
	player["bomb_timer"] = maxf(0.0, float(player["bomb_timer"]) - delta)
	player["buff_timer"] = maxf(0.0, float(player["buff_timer"]) - delta)
	if float(player["reload_timer"]) > 0.0:
		player["reload_timer"] = maxf(0.0, float(player["reload_timer"]) - delta)
		if float(player["reload_timer"]) <= 0.0:
			player["ammo"] = player["max_ammo"]
			_set_message("MAGAZINE RESTORED", 1.0)
	var want_fire := Input.is_key_pressed(KEY_J) or fire_held or touch_fire
	if want_fire:
		_shoot()
	var bomb_now := Input.is_key_pressed(KEY_F) or touch_bomb
	if bomb_now and not previous_bomb:
		_use_code_bomb()
	previous_bomb = bomb_now
	if int(player["ammo"]) <= 0 and float(player["reload_timer"]) <= 0.0:
		_begin_reload()

func _shoot() -> void:
	if float(player["fire_timer"]) > 0.0 or float(player["reload_timer"]) > 0.0 or int(player["ammo"]) <= 0:
		return
	var weapon := int(player["weapon"])
	var cooldown: float = float(WEAPON_COOLDOWN[weapon])
	if float(player["buff_timer"]) > 0.0 and player["buff_kind"] == "fire":
		cooldown *= 0.65
	player["fire_timer"] = cooldown
	player["ammo"] = int(player["ammo"]) - 1
	var origin: Vector2 = player["pos"] + Vector2(PLAYER_SIZE.x * 0.5, 28.0)
	var direction := (aim_target - origin).normalized()
	if direction.length() < 0.1:
		direction = Vector2(float(player["facing"]), 0.0)
	var damage: float = float(WEAPON_DAMAGE[weapon])
	var speed: float = float(WEAPON_SPEED[weapon])
	var size := Vector2(13.0, 4.0)
	if weapon == 1:
		size = Vector2(22.0, 7.0)
	elif weapon == 2:
		size = Vector2(8.0, 3.0)
	bullets.append({"pos": origin, "vel": direction * speed, "damage": damage, "size": size, "color": CYAN if weapon == 1 else ORANGE if weapon == 0 else GREEN})
	if weapon == 2:
		var side := Vector2(-direction.y, direction.x) * 0.08
		bullets.append({"pos": origin, "vel": (direction + side).normalized() * speed, "damage": damage * 0.7, "size": size, "color": GREEN})

func _begin_reload() -> void:
	if int(player["ammo"]) >= int(player["max_ammo"]) or float(player["reload_timer"]) > 0.0:
		return
	player["reload_timer"] = 1.15
	_set_message("RELOADING // HOLD THE LINE", 1.0)

func _set_weapon(index: int) -> void:
	if index < 0 or index >= WEAPON_NAMES.size():
		return
	player["weapon"] = index
	_set_message("LOADOUT // " + WEAPON_NAMES[index], 1.0)

func _use_code_bomb() -> void:
	if mode != "playing" or float(player["bomb_timer"]) > 0.0:
		return
	player["bomb_timer"] = 8.0
	var center: Vector2 = player["pos"] + Vector2(PLAYER_SIZE.x * 0.5, 30.0)
	var defeated := 0
	for enemy in enemies:
		if center.distance_to(enemy["pos"]) < 260.0:
			enemy["hp"] = float(enemy["hp"]) - 35.0
			if enemy["hp"] <= 0.0:
				defeated += 1
	if not boss.is_empty() and center.distance_to(boss["pos"]) < 320.0:
		boss["hp"] = float(boss["hp"]) - 45.0
	score += defeated * 10
	_set_message("CODE BOMB // ERROR FIELD DEPLOYED", 1.3)

func _update_bullets(delta: float) -> void:
	var next: Array[Dictionary] = []
	for bullet in bullets:
		bullet["pos"] = bullet["pos"] + bullet["vel"] * delta
		var hit := false
		for enemy in enemies:
			if _rect_from_point(bullet["pos"], bullet["size"]).intersects(_enemy_rect(enemy)):
				enemy["hp"] = float(enemy["hp"]) - float(bullet["damage"])
				hit = true
				if float(enemy["hp"]) <= 0.0:
					_on_enemy_killed(enemy)
				break
		if not hit and not boss.is_empty() and _rect_from_point(bullet["pos"], bullet["size"]).intersects(_boss_rect()):
			boss["hp"] = float(boss["hp"]) - float(bullet["damage"])
			hit = true
		if not hit and Rect2(-40.0, -40.0, WORLD_SIZE.x + 80.0, WORLD_SIZE.y + 80.0).has_point(bullet["pos"]):
			next.append(bullet)
	bullets = next
	enemies = enemies.filter(func(enemy: Dictionary) -> bool: return float(enemy["hp"]) > 0.0)
	if not boss.is_empty() and float(boss["hp"]) <= 0.0:
		_on_boss_defeated()

func _update_enemy_bullets(delta: float) -> void:
	var next: Array[Dictionary] = []
	for bullet in enemy_bullets:
		bullet["pos"] = bullet["pos"] + bullet["vel"] * delta
		if _rect_from_point(bullet["pos"], bullet["size"]).intersects(_player_rect()):
			_damage_player(float(bullet["damage"]))
			continue
		if Rect2(-60.0, -60.0, WORLD_SIZE.x + 120.0, WORLD_SIZE.y + 120.0).has_point(bullet["pos"]):
			next.append(bullet)
	enemy_bullets = next

func _update_enemies(delta: float) -> void:
	var player_center: Vector2 = player["pos"] + PLAYER_SIZE * 0.5
	for enemy in enemies:
		var pos: Vector2 = enemy["pos"]
		var kind: String = enemy["kind"]
		var direction := signf(player_center.x - pos.x)
		if kind == "virus":
			var target := player_center + Vector2(0.0, -95.0)
			pos = pos.move_toward(target, float(enemy["speed"]) * 60.0 * delta)
		else:
			pos.x = move_toward(pos.x, player_center.x, float(enemy["speed"]) * 60.0 * delta)
			pos.y = GROUND_Y - float(enemy["size"].y)
			if kind == "bug":
				enemy["shoot_timer"] = float(enemy["shoot_timer"]) - delta
				if float(enemy["shoot_timer"]) <= 0.0 and absf(player_center.x - pos.x) < 760.0:
					_enemy_shoot(pos, player_center, 13.0, RED, 430.0)
					enemy["shoot_timer"] = maxf(0.8, 2.5 - wave * 0.08)
			elif kind == "tank":
				enemy["shoot_timer"] = float(enemy["shoot_timer"]) - delta
				if float(enemy["shoot_timer"]) <= 0.0 and absf(player_center.x - pos.x) < 900.0:
					_enemy_shoot(pos, player_center, 20.0, PURPLE, 330.0)
					enemy["shoot_timer"] = 3.0
		enemy["pos"] = pos
		if _enemy_rect(enemy).intersects(_player_rect()) and float(player["hurt_timer"]) <= 0.0:
			_damage_player(12.0 if kind != "tank" else 20.0)
			var push := signf(player_center.x - pos.x)
			player["vel"] = Vector2(push * 260.0, -180.0)

func _enemy_shoot(origin: Vector2, target: Vector2, damage: float, color: Color, speed: float) -> void:
	enemy_bullets.append({"pos": origin, "vel": (target - origin).normalized() * speed, "damage": damage, "size": Vector2(12.0, 6.0), "color": color})

func _update_boss(delta: float) -> void:
	if boss.is_empty():
		return
	var pos: Vector2 = boss["pos"]
	boss["phase_time"] = float(boss["phase_time"]) + delta
	pos.x += sin(float(boss["phase_time"]) * 0.9) * 45.0 * delta
	pos.x = clampf(pos.x, 800.0, 1110.0)
	boss["pos"] = pos
	boss["attack_timer"] = float(boss["attack_timer"]) - delta
	if float(boss["attack_timer"]) <= 0.0:
		var target: Vector2 = player["pos"] + PLAYER_SIZE * 0.5
		_enemy_shoot(pos + Vector2(-40.0, 30.0), target, 24.0, ORANGE, 300.0)
		_enemy_shoot(pos + Vector2(40.0, 30.0), target, 24.0, ORANGE, 300.0)
		boss["attack_timer"] = maxf(0.65, 1.45 - wave * 0.03)
	if _boss_rect().intersects(_player_rect()) and float(player["hurt_timer"]) <= 0.0:
		_damage_player(28.0)

func _update_spawn(delta: float) -> void:
	if not boss.is_empty() or wave % 5 == 0:
		return
	if wave_spawned >= wave_target:
		return
	spawn_timer -= delta
	if spawn_timer <= 0.0 and enemies.size() < 14:
		_spawn_enemy()
		wave_spawned += 1
		spawn_timer = maxf(0.28, 0.9 - wave * 0.04)

func _spawn_enemy() -> void:
	var kind := "virus"
	var roll := rng.randf()
	if wave >= 3 and roll > 0.68:
		kind = "tank"
	elif roll > 0.38:
		kind = "bug"
	var enemy := {}
	if kind == "virus":
		enemy = {"kind": kind, "pos": Vector2(1120.0 + rng.randf_range(0.0, 80.0), rng.randf_range(220.0, 500.0)), "size": Vector2(30.0, 30.0), "hp": 34.0 + wave * 3.0, "max_hp": 34.0 + wave * 3.0, "speed": 2.2 + wave * 0.05, "color": PURPLE, "shoot_timer": 0.0}
	elif kind == "bug":
		enemy = {"kind": kind, "pos": Vector2(1120.0 + rng.randf_range(0.0, 80.0), GROUND_Y - 48.0), "size": Vector2(38.0, 48.0), "hp": 58.0 + wave * 5.0, "max_hp": 58.0 + wave * 5.0, "speed": 1.1 + wave * 0.03, "color": ORANGE, "shoot_timer": 1.2}
	else:
		enemy = {"kind": kind, "pos": Vector2(1120.0 + rng.randf_range(0.0, 80.0), GROUND_Y - 70.0), "size": Vector2(68.0, 70.0), "hp": 125.0 + wave * 9.0, "max_hp": 125.0 + wave * 9.0, "speed": 0.55 + wave * 0.01, "color": Color("52637c"), "shoot_timer": 2.0}
	enemies.append(enemy)

func _check_wave_clear() -> void:
	if not boss.is_empty() or mode != "playing":
		return
	if wave_spawned >= wave_target and wave_kills >= wave_target and enemies.is_empty():
		wave += 1
		wave_kills = 0
		wave_spawned = 0
		wave_target = 4 + wave * 2
		if wave % 5 == 0:
			mode = "boss_warning"
			boss_warning_timer = 2.3
			_set_message("WARNING // BOSS SIGNATURE DETECTED", 2.3)
		else:
			spawn_timer = 0.6
			_set_message("WAVE %02d // SHADOW DATA INBOUND" % wave, 1.6)

func _spawn_boss() -> void:
	boss = {"name": "FIREWALL DRAGON", "pos": Vector2(1010.0, 180.0), "size": Vector2(150.0, 120.0), "hp": 260.0 + wave * 32.0, "max_hp": 260.0 + wave * 32.0, "attack_timer": 0.8, "phase_time": 0.0}
	mode = "playing"
	_set_message("FIREWALL DRAGON // BREAK THE FIREWALL", 2.0)

func _on_enemy_killed(enemy: Dictionary) -> void:
	var points := 10
	if enemy["kind"] == "bug":
		points = 20
	elif enemy["kind"] == "tank":
		points = 35
	score += points
	echoes += 1
	total_kills += 1
	wave_kills += 1
	kills_since_puzzle += 1

func _on_boss_defeated() -> void:
	score += 500
	echoes += 50
	boss.clear()
	wave_kills = wave_target
	_set_message("BOSS PURGED // +50 ECHOES", 2.2)

func _damage_player(amount: float) -> void:
	if float(player["hurt_timer"]) > 0.0 or mode != "playing":
		return
	player["hp"] = maxf(0.0, float(player["hp"]) - amount)
	player["hurt_timer"] = 0.55
	if float(player["hp"]) <= 0.0:
		mode = "game_over"
		fire_held = false
		_set_message("CORE CONNECTION LOST", 3.0)

func _start_puzzle() -> void:
	var a := rng.randi_range(3, 12)
	var b := rng.randi_range(2, 9)
	var operation := rng.randi_range(0, 2)
	var answer := a + b
	var symbol := "+"
	if operation == 1:
		answer = a * b
		symbol = "×"
	elif operation == 2:
		if a < b:
			var temp := a
			a = b
			b = temp
		answer = a - b
		symbol = "−"
	var options := [answer, answer + rng.randi_range(2, 8), answer - rng.randi_range(1, 5)]
	options.shuffle()
	puzzle = {"question": "%d %s %d = ?" % [a, symbol, b], "answer": answer, "options": options, "timer": 7.0}
	puzzle_option_rects.clear()
	mode = "puzzle"
	_set_message("ECHO PUZZLE // ANSWER FAST FOR A BUFF", 2.0)

func _update_puzzle(delta: float) -> void:
	puzzle["timer"] = float(puzzle["timer"]) - delta
	if float(puzzle["timer"]) <= 0.0:
		_finish_puzzle(false)

func _answer_puzzle_at(point: Vector2) -> void:
	for index in puzzle_option_rects.size():
		if puzzle_option_rects[index].has_point(point):
			_answer_puzzle(index)
			return

func _answer_puzzle(index: int) -> void:
	if puzzle.is_empty() or index < 0 or index >= puzzle["options"].size():
		return
	_finish_puzzle(int(puzzle["options"][index]) == int(puzzle["answer"]))

func _finish_puzzle(correct: bool) -> void:
	if correct:
		player["buff_timer"] = 10.0
		player["buff_kind"] = "fire"
		echoes += 5
		_set_message("CORRECT // FIRE RATE BUFF +5 ECHOES", 2.0)
	else:
		player["buff_timer"] = 5.0
		player["buff_kind"] = "slow"
		_set_message("ERROR // MOVEMENT DEBUFF", 2.0)
	kills_since_puzzle = 0
	puzzle.clear()
	mode = "playing"

func _set_message(text: String, duration: float) -> void:
	message = text
	message_timer = duration

func _player_rect() -> Rect2:
	return Rect2(player["pos"], PLAYER_SIZE)

func _enemy_rect(enemy: Dictionary) -> Rect2:
	return Rect2(enemy["pos"], enemy["size"])

func _boss_rect() -> Rect2:
	return Rect2(boss["pos"] - boss["size"] * 0.5, boss["size"])

func _rect_from_point(point: Vector2, rect_size: Vector2) -> Rect2:
	return Rect2(point - rect_size * 0.5, rect_size)

func _draw() -> void:
	_draw_background()
	if mode == "title":
		_draw_title()
	elif mode == "playing" or mode == "paused" or mode == "puzzle" or mode == "boss_warning":
		_draw_arena()
		if mode == "paused":
			_draw_overlay("SYSTEM PAUSED", "Press ESC or ENTER to resume")
		elif mode == "puzzle":
			_draw_puzzle()
		elif mode == "boss_warning":
			_draw_boss_warning()
	elif mode == "game_over":
		_draw_arena()
		_draw_game_over()

func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), INK)
	for row in range(0, 16):
		var y := float(row * 48)
		draw_line(Vector2(0.0, y), Vector2(WORLD_SIZE.x, y), Color(0.0, 0.65, 0.7, 0.07), 1.0)
	for column in range(0, 27):
		var x := float(column * 48)
		draw_line(Vector2(x, 0.0), Vector2(x, WORLD_SIZE.y), Color(0.0, 0.65, 0.7, 0.05), 1.0)
	for index in range(7):
		var x := 80.0 + index * 190.0
		draw_line(Vector2(x, 130.0), Vector2(x + 90.0, 42.0), Color(CYAN, 0.16), 2.0)
		draw_line(Vector2(x + 90.0, 42.0), Vector2(x + 145.0, 42.0), Color(ORANGE, 0.12), 2.0)

func _draw_title() -> void:
	var center := Vector2(WORLD_SIZE.x * 0.5, 190.0)
	draw_string(FONT, center + Vector2(0.0, -40.0), "ECHO", HORIZONTAL_ALIGNMENT_CENTER, 420.0, 64, CYAN)
	draw_string(FONT, center + Vector2(0.0, 34.0), "RAIDERS", HORIZONTAL_ALIGNMENT_CENTER, 420.0, 64, TEXT)
	draw_string(FONT, center + Vector2(0.0, 88.0), "INFORMATION IS THE WEAPON", HORIZONTAL_ALIGNMENT_CENTER, 420.0, 18, ORANGE)
	draw_string(FONT, Vector2(450.0, 290.0), "ECHONET // SHADOW DATA CONTAINMENT", HORIZONTAL_ALIGNMENT_CENTER, 380.0, 16, MUTED)
	_draw_button(start_button, "START RUN", CYAN)
	draw_string(FONT, Vector2(410.0, 450.0), "A / D MOVE     SPACE JUMP     J FIRE     R RELOAD", HORIZONTAL_ALIGNMENT_CENTER, 460.0, 16, TEXT)
	draw_string(FONT, Vector2(410.0, 478.0), "1-3 SWITCH WEAPONS     F CODE BOMB     ESC PAUSE", HORIZONTAL_ALIGNMENT_CENTER, 460.0, 14, MUTED)
	draw_string(FONT, Vector2(390.0, 650.0), "A small replayable vertical slice // PC first // offline", HORIZONTAL_ALIGNMENT_CENTER, 500.0, 14, Color(TEXT, 0.65))

func _draw_arena() -> void:
	# Arena floor and two low-tech platforms keep the combat readable.
	draw_rect(Rect2(0.0, GROUND_Y, WORLD_SIZE.x, WORLD_SIZE.y - GROUND_Y), Color("151d2b"))
	draw_line(Vector2(0.0, GROUND_Y), Vector2(WORLD_SIZE.x, GROUND_Y), CYAN, 2.0)
	draw_rect(Rect2(300.0, 505.0, 210.0, 18.0), Color("26384a"))
	draw_rect(Rect2(780.0, 430.0, 190.0, 18.0), Color("26384a"))
	for x in range(0, 27):
		draw_line(Vector2(x * 48.0, GROUND_Y + 22.0), Vector2(x * 48.0 + 26.0, GROUND_Y + 22.0), Color(CYAN, 0.2), 2.0)
	_draw_player()
	for bullet in bullets:
		draw_rect(_rect_from_point(bullet["pos"], bullet["size"]), bullet["color"])
	for bullet in enemy_bullets:
		draw_rect(_rect_from_point(bullet["pos"], bullet["size"]), bullet["color"])
	for enemy in enemies:
		_draw_enemy(enemy)
	if not boss.is_empty():
		_draw_boss()
	_draw_hud()
	if touch_mode:
		_draw_touch_controls()

func _draw_player() -> void:
	var rect := _player_rect()
	var hurt := float(player["hurt_timer"]) > 0.0
	var body_color := RED if hurt else CYAN
	draw_rect(rect, body_color)
	draw_rect(Rect2(rect.position + Vector2(7.0, 8.0), Vector2(28.0, 20.0)), Color("182838"))
	draw_rect(Rect2(rect.position + Vector2(13.0, 14.0), Vector2(16.0, 5.0)), CYAN_SOFT)
	var gun_end := rect.position + Vector2(PLAYER_SIZE.x if float(player["facing"]) > 0 else 0.0, 30.0)
	var gun_start := rect.position + Vector2(PLAYER_SIZE.x * 0.5, 30.0)
	draw_line(gun_start, gun_end + Vector2(float(player["facing"]) * 22.0, 0.0), ORANGE, 7.0)
	if float(player["buff_timer"]) > 0.0:
		draw_arc(rect.get_center(), 34.0, 0.0, TAU, 32, GREEN, 2.0)

func _draw_enemy(enemy: Dictionary) -> void:
	var rect := _enemy_rect(enemy)
	var color: Color = enemy["color"]
	if enemy["kind"] == "virus":
		draw_circle(rect.get_center(), rect.size.x * 0.5, color)
		draw_line(rect.position, rect.end, RED, 2.0)
		draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), RED, 2.0)
	elif enemy["kind"] == "bug":
		draw_rect(rect, color)
		draw_rect(Rect2(rect.position + Vector2(8.0, 8.0), Vector2(22.0, 14.0)), Color("281a26"))
		draw_line(rect.position + Vector2(5.0, 28.0), rect.position + Vector2(33.0, 28.0), RED, 3.0)
	else:
		draw_rect(rect, color)
		draw_rect(Rect2(rect.position + Vector2(10.0, 12.0), rect.size - Vector2(20.0, 24.0)), Color("1b2638"))
		draw_arc(rect.get_center(), 48.0, 0.0, TAU, 24, CYAN, 2.0)
	_draw_enemy_bar(rect, float(enemy["hp"]) / float(enemy["max_hp"]))

func _draw_boss() -> void:
	var rect := _boss_rect()
	draw_circle(rect.get_center(), 68.0, Color("6b2630"))
	draw_circle(rect.get_center(), 52.0, Color("321923"))
	draw_line(rect.position + Vector2(15.0, 35.0), rect.end - Vector2(15.0, 35.0), ORANGE, 7.0)
	draw_line(Vector2(rect.end.x - 15.0, rect.position.y + 35.0), Vector2(rect.position.x + 15.0, rect.end.y - 35.0), ORANGE, 7.0)
	draw_string(FONT, Vector2(460.0, 35.0), "FIREWALL DRAGON", HORIZONTAL_ALIGNMENT_CENTER, 360.0, 18, TEXT)
	draw_rect(Rect2(430.0, 50.0, 420.0, 14.0), Color("371923"))
	draw_rect(Rect2(430.0, 50.0, 420.0 * clampf(float(boss["hp"]) / float(boss["max_hp"]), 0.0, 1.0), 14.0), ORANGE)

func _draw_enemy_bar(rect: Rect2, ratio: float) -> void:
	draw_rect(Rect2(rect.position + Vector2(0.0, -10.0), Vector2(rect.size.x, 4.0)), Color("351b28"))
	draw_rect(Rect2(rect.position + Vector2(0.0, -10.0), Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), 4.0)), GREEN)

func _draw_hud() -> void:
	var hp_ratio := clampf(float(player["hp"]) / float(player["max_hp"]), 0.0, 1.0)
	var ammo_ratio := clampf(float(player["ammo"]) / float(player["max_ammo"]), 0.0, 1.0)
	draw_string(FONT, Vector2(32.0, 34.0), "RAIDER // SOLDIER", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, TEXT)
	draw_string(FONT, Vector2(32.0, 58.0), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, MUTED)
	draw_rect(Rect2(65.0, 47.0, 220.0, 14.0), Color("301d2a"))
	draw_rect(Rect2(65.0, 47.0, 220.0 * hp_ratio, 14.0), GREEN)
	draw_string(FONT, Vector2(295.0, 59.0), "%d / %d" % [int(player["hp"]), int(player["max_hp"])], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, TEXT)
	draw_string(FONT, Vector2(32.0, 86.0), "AMMO", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, MUTED)
	draw_rect(Rect2(87.0, 75.0, 198.0, 10.0), Color("243047"))
	draw_rect(Rect2(87.0, 75.0, 198.0 * ammo_ratio, 10.0), ORANGE)
	draw_string(FONT, Vector2(295.0, 86.0), "%02d / %02d" % [int(player["ammo"]), int(player["max_ammo"])], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, TEXT)
	if float(player["reload_timer"]) > 0.0:
		draw_string(FONT, Vector2(32.0, 112.0), "RELOADING...", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, ORANGE)
	var weapon := int(player["weapon"])
	draw_string(FONT, Vector2(1000.0, 34.0), "WAVE %02d" % wave, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, CYAN)
	draw_string(FONT, Vector2(1000.0, 62.0), "SCORE %06d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, TEXT)
	draw_string(FONT, Vector2(1000.0, 86.0), "ECHOES %03d" % echoes, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, PURPLE)
	draw_string(FONT, Vector2(1000.0, 116.0), "WEAPON %d // %s" % [weapon + 1, WEAPON_NAMES[weapon]], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, ORANGE)
	draw_string(FONT, Vector2(1000.0, 140.0), "BOMB %s" % ("READY" if float(player["bomb_timer"]) <= 0.0 else "%0.1fs" % float(player["bomb_timer"])), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, CYAN_SOFT)
	if float(player["buff_timer"]) > 0.0:
		draw_string(FONT, Vector2(32.0, 140.0), "BUFF // FIRE RATE %0.1fs" % float(player["buff_timer"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, GREEN if player["buff_kind"] == "fire" else RED)
	if message_timer > 0.0:
		draw_string(FONT, Vector2(400.0, 100.0), message, HORIZONTAL_ALIGNMENT_CENTER, 480.0, 16, CYAN_SOFT)
	draw_string(FONT, Vector2(32.0, 690.0), "A/D MOVE  SPACE JUMP  J FIRE  R RELOAD  F CODE BOMB  ESC PAUSE", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(TEXT, 0.65))

func _draw_touch_controls() -> void:
	_draw_touch_button(Rect2(24.0, 600.0, 125.0, 82.0), "◀", CYAN)
	_draw_touch_button(Rect2(160.0, 600.0, 125.0, 82.0), "▶", CYAN)
	_draw_touch_button(Rect2(850.0, 600.0, 130.0, 82.0), "BOMB", PURPLE)
	_draw_touch_button(Rect2(1000.0, 600.0, 110.0, 82.0), "JUMP", CYAN)
	_draw_touch_button(Rect2(1120.0, 600.0, 130.0, 82.0), "FIRE", ORANGE)

func _draw_touch_button(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect, Color(color, 0.16))
	draw_rect(rect, Color(color, 0.72), false, 2.0)
	draw_string(FONT, rect.position + Vector2(0.0, rect.size.y * 0.5 + 7.0), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 18, color)

func _draw_button(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect, Color(color, 0.13))
	draw_rect(rect, color, false, 2.0)
	draw_string(FONT, rect.position + Vector2(0.0, 40.0), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 24, color)

func _draw_overlay(title: String, subtitle: String) -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.02, 0.04, 0.08, 0.78))
	draw_string(FONT, Vector2(440.0, 300.0), title, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 42, CYAN)
	draw_string(FONT, Vector2(440.0, 350.0), subtitle, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 17, TEXT)

func _draw_boss_warning() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.28, 0.02, 0.04, 0.65))
	draw_string(FONT, Vector2(300.0, 300.0), "BOSS INCOMING", HORIZONTAL_ALIGNMENT_CENTER, 680.0, 54, ORANGE)
	draw_string(FONT, Vector2(300.0, 350.0), "FIREWALL DRAGON // DEFEND THE CORE", HORIZONTAL_ALIGNMENT_CENTER, 680.0, 18, TEXT)

func _draw_puzzle() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.02, 0.04, 0.08, 0.9))
	var box := Rect2(320.0, 160.0, 640.0, 390.0)
	draw_rect(box, PANEL)
	draw_rect(box, CYAN, false, 2.0)
	draw_string(FONT, Vector2(350.0, 215.0), "ECHO PUZZLE CORE", HORIZONTAL_ALIGNMENT_CENTER, 580.0, 28, CYAN)
	draw_string(FONT, Vector2(350.0, 295.0), puzzle["question"], HORIZONTAL_ALIGNMENT_CENTER, 580.0, 42, TEXT)
	var timer_ratio := clampf(float(puzzle["timer"]) / 7.0, 0.0, 1.0)
	draw_rect(Rect2(410.0, 325.0, 460.0, 12.0), Color("39232d"))
	draw_rect(Rect2(410.0, 325.0, 460.0 * timer_ratio, 12.0), GREEN if timer_ratio > 0.35 else RED)
	puzzle_option_rects.clear()
	var options: Array = puzzle["options"]
	for index in options.size():
		var rect := Rect2(365.0 + index * 185.0, 380.0, 150.0, 72.0)
		puzzle_option_rects.append(rect)
		draw_rect(rect, Color(CYAN, 0.1))
		draw_rect(rect, CYAN, false, 2.0)
		draw_string(FONT, rect.position + Vector2(0.0, 45.0), "%d   [%d]" % [int(options[index]), index + 1], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22, TEXT)
	draw_string(FONT, Vector2(350.0, 505.0), "CORRECT = FIRE RATE BUFF + ECHOES // WRONG OR TIMEOUT = SLOW", HORIZONTAL_ALIGNMENT_CENTER, 580.0, 14, MUTED)

func _draw_game_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.02, 0.01, 0.03, 0.86))
	draw_string(FONT, Vector2(350.0, 245.0), "SYSTEM COMPROMISED", HORIZONTAL_ALIGNMENT_CENTER, 580.0, 46, RED)
	draw_string(FONT, Vector2(350.0, 300.0), "THE ECHO CORE HAS FALLEN", HORIZONTAL_ALIGNMENT_CENTER, 580.0, 18, TEXT)
	draw_string(FONT, Vector2(350.0, 355.0), "SCORE %06d    ECHOES %03d    WAVE %02d" % [score, echoes, wave], HORIZONTAL_ALIGNMENT_CENTER, 580.0, 20, CYAN)
	_draw_button(restart_button, "RETRY RUN", ORANGE)
	draw_string(FONT, Vector2(420.0, 580.0), "ENTER // RETURN TO TITLE", HORIZONTAL_ALIGNMENT_CENTER, 440.0, 15, MUTED)
