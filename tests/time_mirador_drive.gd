extends SceneTree
## Short local real-vehicle trials. One initial placement per trial, then
## normal controls only. Route-wide drive smoke remains separate.
const RUNS := {
	"concrete": [Vector2(-471.5,-142.5),Vector2(-475.5,-143.0),Vector2(-477.8,-140.5),Vector2(-477.0,-136.0),Vector2(-475.5,-132.3)],
	"gravel": [Vector2(-479.5,-198),Vector2(-479,-203.4),Vector2(-476.7,-208),Vector2(-474.5,-212.8),Vector2(-478.8,-223),Vector2(-488.2,-246),Vector2(-499.1,-274),Vector2(-505.2,-289)]
}
func _initialize()->void: call_deferred("_run")
func _run()->void:
	var map:=load("res://game/world/subida_al_time/subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	await physics_frame
	var truck:=load("res://game/vehicles/white_truck.tscn").instantiate() as VehicleDrive
	root.add_child(truck)
	var body:=truck.body as CharacterBody3D
	var space:=map.get_world_3d().direct_space_state
	var failures:=0
	for run:String in RUNS:
		var points:Array=RUNS[run]
		var path:=PackedVector2Array([points[0]])
		for i:int in range(points.size()-1):
			var a:Vector2=points[i];var b:Vector2=points[i+1]
			var steps:=maxi(1,ceili(a.distance_to(b)/0.6))
			for j:int in range(1,steps+1):path.append(a.lerp(b,float(j)/steps))
		var first:=path[0];var direction:=(path[2]-first).normalized()
		var ray:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(first.x,270,first.y),Vector3(first.x,240,first.y),WorldLayers.ROAD))
		if ray.is_empty(): failures+=1; continue
		truck.reset_to(Transform3D(Basis.looking_at(Vector3(direction.x,0,direction.y)),ray.position+Vector3.UP*0.35))
		truck.set_controls(0,0,0)
		for i:int in range(30):await physics_frame
		var index:=0;var ticks:=0;var wall:=0;var air:=0;var distance:=0.0;var last:=truck.vehicle_transform().origin
		for tick:int in range(4000):
			ticks=tick
			var pose:=truck.vehicle_transform();var p:=Vector2(pose.origin.x,pose.origin.z)
			var closest:=INF
			for j:int in range(index,mini(path.size(),index+18)):
				var d:=p.distance_squared_to(path[j])
				if d<closest:closest=d;index=j
			distance+=Vector2(pose.origin.x-last.x,pose.origin.z-last.z).length();last=pose.origin
			if body.is_on_wall():wall+=1
			if not body.is_on_floor():air+=1
			if index>=path.size()-2 and p.distance_to(path[-1])<1.6:break
			if closest>25.0:break
			var target:=path[mini(index+4,path.size()-1)]
			var aim:=(target-p).normalized()
			var forward:=-pose.basis.z;forward.y=0;forward=forward.normalized()
			var angle:=forward.signed_angle_to(Vector3(aim.x,0,aim.y),Vector3.UP)
			var throttle:=0.26 if absf(angle)<0.6 else 0.16
			var brake:=0.0 if truck.speed_kmh()<9 else 0.20
			truck.set_controls(throttle if brake==0.0 else 0.0,brake,clampf(-angle*2.35,-1,1))
			await physics_frame
		truck.set_controls(0,1,0)
		var passed:=index>=path.size()-2 and wall==0 and air==0 and truck.cargo.count()==truck.cargo.CAPACITY and is_equal_approx(truck.condition_percent(),100.0)
		print("MIRADOR DRIVE ",run," index=",index,"/",path.size()-1," ticks=",ticks," distance=",distance," wall=",wall," airborne=",air," cargo=",truck.cargo.count()," condition=",truck.condition_percent()," passed=",passed," position=",truck.vehicle_transform().origin)
		if not passed:failures+=1
	quit(failures)
