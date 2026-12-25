extends SceneTree
# Confirm both the original LP-1 and the new church/yard are truly driveable.
const DIR:="res://game/world/subida_al_time/"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var map:=load(DIR+"subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	await physics_frame
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DIR+"angustias_layout.json"))
	var branch:=map.get_node_or_null("TrafficRoutes/lp120_angustias") as Path3D
	if branch==null or branch.curve.point_count<100:push_error("Missing mapped LP-120");quit(1);return
	var truck:=load("res://game/vehicles/white_truck.tscn").instantiate() as VehicleDrive
	root.add_child(truck)
	var body:=truck.body as CharacterBody3D
	var space:=map.get_world_3d().direct_space_state
	var bad:=0;var checked:=0
	for run:String in ["road_test","lot_test"]:
		var waypoints:=PackedVector2Array()
		for row:Array in data[run]:waypoints.append(Vector2(float(row[0]),float(row[1])))
		var path:=PackedVector2Array([waypoints[0]])
		for i:int in range(waypoints.size()-1):
			var a:=waypoints[i];var b:=waypoints[i+1]
			var n:=maxi(1,ceili(a.distance_to(b)/0.6))
			for j:int in range(1,n+1):path.append(a.lerp(b,float(j)/n))
		var prior:=Vector3.ZERO
		var highest:=0.0
		var box:=BoxShape3D.new();box.size=Vector3(1.95,1.9,3.2)
		for i:int in range(path.size()):
			var p:=path[i]
			var forward:=(path[mini(i+2,path.size()-1)]-path[maxi(0,i-2)]).normalized()
			var centre:=Vector3.ZERO
			for offset:float in [-0.75,0,0.75]:
				var q:=p+forward.orthogonal()*offset
				var a:=Vector3(q.x,-80,q.y);var b:=Vector3(q.x,-245,q.y)
				var road:=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,WorldLayers.ROAD))
				var terrain:=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,WorldLayers.TERRAIN))
				checked+=1
				if road.is_empty() or (not terrain.is_empty() and terrain.position.y>road.position.y+0.07):
					bad+=1
					if bad<20:print(run," SURFACE ",q," road=",road.get("position")," terrain=",terrain.get("position"))
					continue
				if offset==0.0:centre=road.position
			if centre==Vector3.ZERO:continue
			if prior!=Vector3.ZERO:
				var grade:=absf(centre.y-prior.y)/maxf(0.001,Vector2(centre.x-prior.x,centre.z-prior.z).length())
				highest=maxf(highest,grade)
				if grade>0.22:
					bad+=1
					if bad<20:print(run," GRADE ",grade," at ",centre)
			prior=centre
			var query:=PhysicsShapeQueryParameters3D.new();query.shape=box
			query.transform=Transform3D(Basis.looking_at(Vector3(forward.x,0,forward.y)),centre+Vector3.UP*1.12)
			query.collision_mask=WorldLayers.PROPS|WorldLayers.BUILDINGS
			var obstacles:=space.intersect_shape(query,1)
			if not obstacles.is_empty():
				bad+=1
				if bad<20:print(run," OBSTACLE ",centre," ",obstacles[0].collider.name)
		print("ANGUSTIAS ",run," rays=",checked," failures=",bad," max_grade=",highest)
		if bad>0:continue
		var first:=path[0];var dir:=(path[2]-first).normalized()
		var ray:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(first.x,-80,first.y),Vector3(first.x,-245,first.y),WorldLayers.ROAD))
		truck.reset_to(Transform3D(Basis.looking_at(Vector3(dir.x,0,dir.y)),ray.position+Vector3.UP*0.35))
		truck.set_controls(0,0,0)
		for i:int in range(30):await physics_frame
		if not body.is_on_floor():bad+=1;continue
		var index:=0;var ticks:=0;var wall:=0;var air:=0;var distance:=0.0;var last:=truck.vehicle_transform().origin
		for tick:int in range(12000):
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
			var throttle:=0.3 if absf(angle)<0.6 else 0.16
			var brake:=0.0 if truck.speed_kmh()<13 else 0.20
			truck.set_controls(throttle if brake==0.0 else 0.0,brake,clampf(-angle*2.35,-1,1))
			await physics_frame
		truck.set_controls(0,1,0)
		var passed:=index>=path.size()-2 and wall==0 and air==0 and truck.cargo.count()==truck.cargo.CAPACITY and is_equal_approx(truck.condition_percent(),100.0)
		print("ANGUSTIAS DRIVE ",run," ",index,"/",path.size()-1," ticks=",ticks," distance=",distance," wall=",wall," airborne=",air," cargo=",truck.cargo.count()," condition=",truck.condition_percent()," passed=",passed)
		if not passed:bad+=1
	print("ANGUSTIAS total support ",checked," failures=",bad)
	quit(0 if bad==0 else 1)
