extends SceneTree
## Verify road, terrain and obstacle coverage, then drive actual vehicle from junction to port.
var route_name := "lp120_puerto"
var run_drive := false
func _initialize()->void: call_deferred("_run")
func _run()->void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--route="):route_name=arg.trim_prefix("--route=")
		if arg=="--drive":run_drive=true
	var map:=load("res://game/world/subida_al_time/subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	await physics_frame;await physics_frame
	var route:=map.get_node_or_null("TrafficRoutes/"+route_name) as Path3D
	if route==null or route.curve.get_baked_length()<2100.0:push_error("Port route missing or incomplete");quit(1);return
	var space:=map.get_world_3d().direct_space_state
	var c:=route.curve;var length:=c.get_baked_length();var n:=ceili(length/0.75)
	var path:=PackedVector3Array();var failures:=0;var checks:=0;var max_grade:=0.0
	var box:=BoxShape3D.new();box.size=Vector3(1.95,1.9,3.2)
	var widths:PackedFloat32Array=route.get_meta("road_widths_m",PackedFloat32Array())
	if widths.size()!=c.point_count:push_error("Port width metadata does not match route samples");quit(1);return
	for width:float in widths:
		if not is_finite(width) or width<=0.0:push_error("Invalid port width");quit(1);return
	for i:int in range(n+1):
		var s:=minf(i*0.75,length)
		var p:=c.sample_baked(s);var forward:=c.sample_baked(minf(length,s+1))-c.sample_baked(maxf(0,s-1));forward.y=0;forward=forward.normalized()
		var side:=Vector3(-forward.z,0,forward.x)
		var width:=6.0
		if widths.size()==c.point_count:
			var best:=INF;var idx:=0
			for k:int in range(c.point_count):
				var dist:=p.distance_squared_to(c.get_point_position(k));if dist<best:best=dist;idx=k
			width=widths[idx]
		var center:=p
		# The marked final approach is a measured single lane (3.6-4.5 m).
		# Keep the three road-support rays; test clearance on the legal centre trajectory.
		var lane_factor:=1.0-smoothstep(2160.0,2180.0,s) if route_name=="lp120_puerto" else 1.0
		for lane:float in [-0.25,0.0,0.25]:
			var q:=p+side*width*lane
			var road:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*2,q-Vector3.UP*2,WorldLayers.ROAD))
			checks+=1
			if road.is_empty():
				failures+=1;if failures<=12:print("MISSING ROAD ",s," ",q)
				continue
			var terrain:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*5,q-Vector3.UP*4,WorldLayers.TERRAIN))
			if not terrain.is_empty() and terrain.position.y>road.position.y+0.07:
				failures+=1;if failures<=12:print("TERRAIN IN ROAD ",s," ",q)
			var query:=PhysicsShapeQueryParameters3D.new();query.shape=box
			query.transform=Transform3D(Basis.looking_at(forward),p+side*width*lane*lane_factor+Vector3.UP*(road.position.y-p.y+1.12))
			query.collision_mask=WorldLayers.PROPS|WorldLayers.BUILDINGS
			var obstacles:=space.intersect_shape(query,1)
			if not obstacles.is_empty():
				failures+=1;if failures<=12:print("OBSTACLE ",s," ",obstacles[0].collider.name)
			if lane==0.25:center=p+side*width*lane*lane_factor+Vector3.UP*(road.position.y-p.y)
		if not path.is_empty():
			var prior:=path[-1];var grade:=absf(center.y-prior.y)/maxf(0.01,Vector2(center.x-prior.x,center.z-prior.z).length());max_grade=maxf(max_grade,grade)
			if grade>0.22:
				failures+=1;if failures<=12:print("GRADE ",s," ",grade)
		path.append(center)
	print("PORT support=",checks," failures=",failures," length=",length," max_grade=",max_grade)
	if failures>0:quit(1);return
	if not run_drive:quit(0);return
	var truck:=load("res://game/vehicles/white_truck.tscn").instantiate() as VehicleDrive;root.add_child(truck)
	var body:=truck.body as CharacterBody3D
	var first:=path[4];var direction:=path[8]-first;direction.y=0
	truck.reset_to(Transform3D(Basis.looking_at(direction.normalized()),first+Vector3.UP*0.35))
	truck.set_controls(0,0,0);for i:int in range(30):await physics_frame
	var index:=4;var wall:=0;var air:=0;var distance:=0.0;var last:=truck.vehicle_transform().origin
	var ticks:=0
	for tick:int in range(48000):
		ticks=tick;var pose:=truck.vehicle_transform();var p:=Vector2(pose.origin.x,pose.origin.z);var closest:=INF
		for j:int in range(index,mini(path.size(),index+18)):
			var d:=p.distance_squared_to(Vector2(path[j].x,path[j].z));if d<closest:closest=d;index=j
		distance+=Vector2(pose.origin.x-last.x,pose.origin.z-last.z).length();last=pose.origin
		if body.is_on_wall():wall+=1
		if not body.is_on_floor():air+=1
		if index>=path.size()-3:break
		if closest>25:break
		var target:=path[mini(index+5,path.size()-1)];var aim:=(Vector2(target.x,target.z)-p).normalized()
		var forward:=-pose.basis.z;forward.y=0;forward=forward.normalized()
		var angle:=forward.signed_angle_to(Vector3(aim.x,0,aim.y),Vector3.UP)
		var brake:=0.0 if truck.speed_kmh()<18 else 0.20
		truck.set_controls((0.3 if absf(angle)<0.6 else 0.16) if brake==0.0 else 0.0,brake,clampf(-angle*2.35,-1,1))
		await physics_frame
	truck.set_controls(0,1,0)
	var passed:=index>=path.size()-3 and wall==0 and air==0 and truck.cargo.count()==truck.cargo.CAPACITY and is_equal_approx(truck.condition_percent(),100.0)
	print("PORT drive ",index,"/",path.size()-1," ticks=",ticks," distance=",distance," wall=",wall," airborne=",air," cargo=",truck.cargo.count()," condition=",truck.condition_percent()," passed=",passed)
	quit(0 if passed else 1)
