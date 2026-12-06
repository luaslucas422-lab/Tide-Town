extends Node
## Global game state: money, wanted level, clock, tide, weather.

signal money_changed(amount: int)
signal wanted_changed(stars: int)
signal toast(text: String, color: Color)

enum Weather { CLEAR, FOG, BIG_WAVES, STORM, HURRICANE }
const WEATHER_NAMES := ["SUNNY", "FOGGY", "BIG WAVES", "STORM", "HURRICANE"]

# --- Tuning ---------------------------------------------------------------
const SECONDS_PER_HOUR := 30.0     # 24 in-game hours = 12 real minutes
const TIDE_PERIOD := 480.0         # one full tide cycle = 8 real minutes
const TIDE_RANGE := 0.9            # water goes from -0.9 m to +0.9 m
const BEACH_TOP := 1.5             # height of the city / top of beach
const BEACH_SLOPE := 0.04          # beach drops 4 cm per metre toward the sea

var money := 50
var wanted := 0
var wanted_cool := 0.0
var hours := 10.0                  # time of day, 0..24
var day := 1
var clock := 0.0                   # seconds since start (drives waves + tide)
var tide := 0.0
var weather: int = Weather.CLEAR
var weather_timer := 150.0

# Smoothed weather parameters (read by world / ocean / sky)
var wave_amp := 0.3
var fog := 0.0
var rain := 0.0
var storm_dark := 0.0

var player: Node3D = null
var world: Node3D = null
var police_spawn := Vector3(-60, 1.6, 115)


func _process(delta: float) -> void:
	clock += delta
	hours += delta / SECONDS_PER_HOUR
	if hours >= 24.0:
		hours -= 24.0
		day += 1
		toast.emit("DAY %d" % day, Color(1, 0.9, 0.5))
	tide = TIDE_RANGE * cos(TAU * clock / TIDE_PERIOD + 0.6)
	_update_weather(delta)
	_update_wanted(delta)


# --- Money ----------------------------------------------------------------
func add_money(amount: int) -> void:
	money = max(0, money + amount)
	money_changed.emit(money)
	if amount > 0:
		toast.emit("+$%d" % amount, Color(0.4, 1.0, 0.45))
	elif amount < 0:
		toast.emit("-$%d" % -amount, Color(1.0, 0.4, 0.4))


# --- Water ----------------------------------------------------------------
func shore_z() -> float:
	return (tide - BEACH_TOP) / BEACH_SLOPE

## Must match shaders/ocean.gdshader exactly.
func wave_height(x: float, z: float) -> float:
	var fade: float = clamp((shore_z() - z) / 15.0, 0.15, 1.0)
	var t := clock
	return wave_amp * fade * (sin(x * 0.08 + t * 1.1) * 0.5 \
		+ sin(z * 0.13 - t * 1.4 + x * 0.03) * 0.35 \
		+ sin((x + z) * 0.21 + t * 2.0) * 0.15)

func water_y_at(p: Vector3) -> float:
	return tide + wave_height(p.x, p.z)

func tide_text() -> String:
	var rising := sin(TAU * clock / TIDE_PERIOD + 0.6) < 0.0
	var state := "MID"
	if tide > 0.6:
		state = "HIGH"
	elif tide < -0.6:
		state = "LOW"
	return "TIDE %s %s" % [state, "^" if rising else "v"]


# --- Day / night ----------------------------------------------------------
func sun_angle() -> float:
	return (hours - 6.0) / 12.0 * PI

func daylight() -> float:
	return smoothstep(-0.12, 0.25, sin(sun_angle()))

func clock_text() -> String:
	var h := int(hours)
	var m := int((hours - h) * 60.0)
	return "%02d:%02d" % [h, m]


# --- Weather --------------------------------------------------------------
func set_weather(w: int) -> void:
	weather = w
	weather_timer = randf_range(120.0, 240.0)
	var c := Color(0.8, 0.9, 1.0)
	if w == Weather.HURRICANE:
		c = Color(1, 0.35, 0.3)
		toast.emit("HURRICANE WARNING!", c)
	else:
		toast.emit("Weather: " + WEATHER_NAMES[w], c)

func _update_weather(delta: float) -> void:
	weather_timer -= delta
	if weather_timer <= 0.0:
		var r := randf()
		if r < 0.40: set_weather(Weather.CLEAR)
		elif r < 0.58: set_weather(Weather.FOG)
		elif r < 0.76: set_weather(Weather.BIG_WAVES)
		elif r < 0.92: set_weather(Weather.STORM)
		else: set_weather(Weather.HURRICANE)
	var t_amp := 0.3
	var t_fog := 0.0
	var t_rain := 0.0
	var t_dark := 0.0
	match weather:
		Weather.FOG:
			t_fog = 1.0
		Weather.BIG_WAVES:
			t_amp = 0.9
		Weather.STORM:
			t_amp = 0.7; t_rain = 0.6; t_dark = 0.55; t_fog = 0.25
		Weather.HURRICANE:
			t_amp = 1.25; t_rain = 1.0; t_dark = 0.8; t_fog = 0.45
	var k: float = clamp(delta * 0.15, 0.0, 1.0)
	wave_amp = lerp(wave_amp, t_amp, k)
	fog = lerp(fog, t_fog, k)
	rain = lerp(rain, t_rain, k)
	storm_dark = lerp(storm_dark, t_dark, k)


# --- Crime ----------------------------------------------------------------
## Called when the player does something illegal at `pos`.
func crime(pos: Vector3, victim: Node = null, severity: int = 1) -> void:
	var witnesses := 0
	for n in get_tree().get_nodes_in_group("npc"):
		if n == victim or not n.has_method("panic"):
			continue
		var d: float = n.global_position.distance_to(pos)
		if n.is_police and d < 30.0:
			witnesses += 2
		elif d < 14.0 and not n.is_down():
			witnesses += 1
			n.panic(pos)
	if witnesses > 0:
		set_wanted(wanted + severity)
	else:
		toast.emit("Nobody saw that...", Color(0.8, 0.8, 0.8))

func set_wanted(stars: int) -> void:
	stars = clamp(stars, 0, 5)
	if stars > wanted:
		toast.emit("WANTED " + "*".repeat(stars), Color(1, 0.3, 0.3))
	wanted = stars
	wanted_cool = 0.0
	wanted_changed.emit(wanted)

func _update_wanted(delta: float) -> void:
	if wanted <= 0 or player == null:
		return
	var close := false
	for n in get_tree().get_nodes_in_group("police"):
		if n.global_position.distance_to(player.global_position) < 22.0 and not n.is_down():
			close = true
			break
	if close:
		wanted_cool = 0.0
	else:
		wanted_cool += delta
		if wanted_cool > 18.0:
			wanted_cool = 0.0
			wanted -= 1
			wanted_changed.emit(wanted)
			toast.emit("Lost them..." if wanted == 0 else "WANTED " + "*".repeat(wanted), Color(1, 0.85, 0.4))

func busted() -> void:
	var fine := int(money * 0.25)
	money -= fine
	money_changed.emit(money)
	wanted = 0
	wanted_changed.emit(0)
	toast.emit("BUSTED! Fine: $%d" % fine, Color(0.4, 0.6, 1.0))
	for n in get_tree().get_nodes_in_group("police"):
		n.queue_free()
	if player and player.has_method("teleport"):
		player.teleport(police_spawn)
