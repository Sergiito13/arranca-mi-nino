extends SceneTree
## Drive the real CharacterBody across the generated route at fixed physics
## ticks using the normal control interface. No teleportation after start.
var _widths := PackedFloat32Array()
const MAX_TICKS: int = 100000
var _curve: Curve3D
var _truck: VehicleDrive
var _body: CharacterBody3D

func _initialize() -> void:
	call_deferred("_run")

func _lane(i: int) -> Vector3:
	var a: Vector3=_curve.get_point_position(maxi(i-1,0))
	var b: Vector3=_curve.get_point_position(mini(i+1,_curve.point_count-1))
	var tangent: Vector3=Vector3(b.x-a.x,0,b.z-a.z).normalized()
	return _curve.get_point_position(i)+Vector3(-tangent.z,0,tangent.x)*(_widths[i]*0.25)

func _run() -> void:
	# Fixed-tick headless tests must not inherit the player's wall-time FPS cap.
	if DisplayServer.get_name() == "headless": Engine.max_fps = 0
	var all: bool="--all" in OS.get_cmdline_user_args()
	var map: MapRoot=(load("res://game/world/subida_al_time/subida_al_time.tscn") as PackedScene).instantiate()
	root.add_child(map)
	var path: Path3D = map.get_node("TrafficRoutes/lp1_principal") as Path3D
	_curve = path.curve
	_widths = path.get_meta(&"road_widths_m", PackedFloat32Array())
	if _widths.size() != _curve.point_count:
		push_error("Missing measured route widths"); quit(1); return
	_truck=(load("res://game/vehicles/white_truck.tscn") as PackedScene).instantiate()
	root.add_child(_truck)
	_body=_truck.body as CharacterBody3D
	var spawn: Transform3D=map.player_start().global_transform
	var index: int=0
	var best: float=INF
	for i: int in range(_curve.point_count):
		var d: float=_lane(i).distance_squared_to(spawn.origin)
		if d<best: best=d;index=i
	if all:
		index=3
		var forward: Vector3=(_lane(index+2)-_lane(index)).normalized()
		spawn=Transform3D(Basis.looking_at(Vector3(forward.x,0,forward.z)),_lane(index)+Vector3.UP*0.35)
	_truck.reset_to(spawn)
	# The test spawns above the real road to let gravity establish contact.
	# Start the driving measurement only once physically grounded; a failure
	# to settle within half a second remains a hard test failure.
	var settled: bool = false
	for i: int in range(30):
		await physics_frame
		if _body.is_on_floor():
			settled = true
			print("Initial road contact after %d settling ticks" % (i+1))
			break
	if not settled:
		push_error("Vehicle never settled on the road before the route trial"); quit(1); return
	var initial: int=index
	var target: int=_curve.point_count-4
	var furthest: int=index
	var stagnant: int=0
	var last_speed: float=0
	var dips: int=0
	var wall_ticks: int=0
	var road_wall_ticks: int=0
	var airborne_ticks: int=0
	var max_lateral: float=0
	var distance_travelled: float=0
	var last_position: Vector3=_truck.vehicle_transform().origin
	var elapsed_start: int=Time.get_ticks_msec()
	for tick: int in range(MAX_TICKS):
		var pose: Transform3D=_truck.vehicle_transform()
		var p: Vector3=pose.origin
		var distance: float=INF
		for i: int in range(maxi(initial,index-2),mini(target+1,index+13)):
			var lane: Vector3=_lane(i)
			var d: float=Vector2(lane.x-p.x,lane.z-p.z).length_squared()
			if d<distance:distance=d;index=i
		max_lateral=maxf(max_lateral,sqrt(distance))
		if index>furthest:
			furthest=index;stagnant=0
		else:stagnant+=1
		var speed: float=_truck.speed_kmh()
		distance_travelled+=Vector2(p.x-last_position.x,p.z-last_position.z).length()
		last_position=p
		if _body.is_on_wall():
			wall_ticks+=1
			for i: int in range(_body.get_slide_collision_count()):
				var contact: KinematicCollision3D=_body.get_slide_collision(i)
				var collider: Object=contact.get_collider()
				if collider is StaticBody3D and collider.collision_layer==WorldLayers.ROAD and absf(contact.get_normal().y)<0.65:
					road_wall_ticks+=1
		if not _body.is_on_floor():
			airborne_ticks+=1
			if airborne_ticks<=12: _log_contact("AIRBORNE",index,tick,speed)
		if last_speed>=8 and speed<3:
			dips+=1
			if dips<=15: _log_contact("DIP",index,tick,speed)
		last_speed=speed
		if furthest>=target-1:
			print("COMPLETED start=%d end=%d ticks=%d distance=%.1fm dips=%d wall_ticks=%d road_wall_ticks=%d airborne_ticks=%d max_lane_offset=%.2fm wall_clock=%dms" % [initial,furthest,tick,distance_travelled,dips,wall_ticks,road_wall_ticks,airborne_ticks,max_lateral,Time.get_ticks_msec()-elapsed_start])
			var intact: bool = _truck.cargo.count() == _truck.cargo.CAPACITY
			print("Bunches retained on normal route: ", _truck.cargo.count())
			var undamaged: bool = is_equal_approx(_truck.condition_percent(), 100.0)
			print("Vehicle condition on normal route: %.1f%%" % _truck.condition_percent())
			quit(0 if dips == 0 and wall_ticks == 0 and airborne_ticks == 0 and intact and undamaged else 1)
			return
		if stagnant>300 or p.y<_curve.get_point_position(index).y-3.0 or sqrt(distance)>7.0:
			_log_contact("BLOCKED",index,tick,speed)
			print("STOP start=%d reached=%d ticks=%d distance=%.1fm dips=%d wall_ticks=%d road_wall_ticks=%d airborne_ticks=%d max_lane_offset=%.2fm wall_clock=%dms" % [initial,furthest,tick,distance_travelled,dips,wall_ticks,road_wall_ticks,airborne_ticks,max_lateral,Time.get_ticks_msec()-elapsed_start])
			quit(1)
			return
		var lookahead: int=clampi(roundi(2.0+speed/13.0),2,5)
		var aim: Vector3=_lane(mini(index+lookahead,target))
		var direction: Vector3=Vector3(aim.x-p.x,0,aim.z-p.z).normalized()
		var forward: Vector3=-pose.basis.z
		forward.y=0;forward=forward.normalized()
		var angle: float=forward.signed_angle_to(direction,Vector3.UP)
		var next_dir: Vector3=_lane(mini(index+lookahead+3,target))-_lane(mini(index+lookahead,target))
		var now_dir: Vector3=_lane(mini(index+lookahead,target))-_lane(index)
		var curvature: float=Vector2(now_dir.x,now_dir.z).angle_to(Vector2(next_dir.x,next_dir.z))
		var throttle: float=lerpf(0.50,0.13,clampf(maxf(absf(angle)*1.25,absf(curvature)*1.1),0,1))
		_truck.set_controls(throttle,0.0,clampf(-angle*2.35,-1,1))
		await physics_frame
	push_error("Route trial exceeded fixed-tick limit")
	quit(1)

func _log_contact(label: String,index: int,tick: int,speed: float) -> void:
	var contacts: Array[String]=[]
	for i: int in range(_body.get_slide_collision_count()):
		var contact: KinematicCollision3D=_body.get_slide_collision(i)
		var collider: Object=contact.get_collider()
		contacts.append("%s n=%s" % [str(collider.name) if collider is Node else "?",str(contact.get_normal())])
	print("%s i=%d tick=%d speed=%.2f pos=%s floor=%s wall=%s contacts=%s" % [label,index,tick,speed,_truck.vehicle_transform().origin,_body.is_on_floor(),_body.is_on_wall(),contacts])
