extends Node3D
## Drives the Prototype Kit demo: the camera circles the kit once a minute and
## the coins spin about their centres, which is where their origin is. It also
## turns the sun's shadows off under Compatibility. The pieces and the GridMap
## need no script. Leave this file out of your own project.

const ORBIT_SECONDS := 60.0
const FOCUS := Vector3(0.0, 0.6, 0.0)
const RADIUS := 13.0
const HEIGHT := 7.0
const START_ANGLE := deg_to_rad(38.0)
const COIN_TURNS_PER_SECOND := 0.5

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun

var _time := 0.0


func _ready() -> void:
	# Compatibility draws a light that casts shadows in an extra pass with less
	# accurate blending. With this sun and sky that turned every sunlit face
	# white, so the demo keeps shadows for Forward+ and Mobile only.
	sun.shadow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_update()


func _process(delta: float) -> void:
	_time = fmod(_time + delta, ORBIT_SECONDS)
	_update()


func _update() -> void:
	var angle := START_ANGLE + TAU * _time / ORBIT_SECONDS
	camera.position = FOCUS + Vector3(sin(angle) * RADIUS, HEIGHT, cos(angle) * RADIUS)
	camera.look_at(to_global(FOCUS))
	for coin: Node3D in get_tree().get_nodes_in_group("coins"):
		coin.rotation.y = TAU * COIN_TURNS_PER_SECOND * _time
