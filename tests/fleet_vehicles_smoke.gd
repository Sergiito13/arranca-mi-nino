extends SceneTree
const IDS: Array[StringName] = [&"dyna",&"bus_tilp",&"lancia_037",&"corsa_cicar"]
const TEST_TRACK = preload("res://game/world/test_track.tscn")
const SESSION_PATH = "res://game/driving_session.tscn"
var checks:int=0
var failures:int=0
var truck:VehicleDrive
var body:CharacterBody3D
var output:String

func _initialize()->void:
	call_deferred("_run")

func _check(valid:bool,label:String)->void:
	checks+=1
	if not valid:
		failures+=1
		push_error(label)

func _floor()->void:
	var floor:=StaticBody3D.new()
	floor.position.y=-0.5
	floor.collision_layer=WorldLayers.ROAD
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(600,1,1200)
	collider.shape=shape
	floor.add_child(collider)
	root.add_child(floor)
	if not output.is_empty():
		var mesh:=MeshInstance3D.new()
		var plane:=PlaneMesh.new()
		plane.size=Vector2(600,1200)
		mesh.mesh=plane
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("#b2ad9e")
		mesh.material_override=mat
		root.add_child(mesh)

func _ticks(n:int,throttle:float,brake:float,steering:float=0)->void:
	truck.set_controls(throttle,brake,steering)
	for i:int in range(n):
		await physics_frame

func _reset(load_count:int)->void:
	truck.service_vehicle()
	truck.reset_to(Transform3D(Basis.IDENTITY,Vector3.UP*0.65))
	_check(truck.try_load_count(load_count),"valid load accepted")
	await _ticks(45,0,0)
	_check(body.is_on_floor(),"vehicle settled with real tyre hulls")

func _reach(kmh:float)->void:
	var p:VehiclePhysicalProfile=truck.config.physical
	var top:float=minf(truck.config.max_forward_kmh,p.speed_limit_mps(1)*3.6) if p.manual_sequential else truck.config.max_forward_kmh
	truck.set_controls(kmh/top,0,0)
	for i:int in range(900):
		await physics_frame
		if absf(truck.speed_kmh()-kmh)<0.18:
			break
	_check(absf(truck.speed_kmh()-kmh)<0.3,"controlled approach speed")

func _brake(load_count:int)->Vector2:
	await _reset(load_count)
	await _ticks(120,1,0)
	var acceleration:float=truck.speed_kmh()
	await _reach(40)
	var origin:float=body.position.z
	truck.set_controls(0,1,0)
	for i:int in range(500):
		await physics_frame
		if truck.signed_speed_mps()<=0.01:
			break
	var distance:float=origin-body.position.z
	_check(distance>1 and body.is_on_floor() and truck.cargo.count()==load_count and truck.condition_percent()==100,"safe equal-speed loaded/empty braking")
	return Vector2(acceleration,distance)

func _geometry(drive:VehicleDrive)->void:
	var visual:Node3D=drive.body.get_node("Visual")
	var hubs:Array=visual.get("_hubs")
	_check(hubs.size()==4 and visual.get_node_or_null("Suspension")!=null,"four independent hubs and sprung body")
	for h:Node3D in hubs:
		_check(h.get_node("Wheel").get_child_count()>0 and h.position.y>0.1,"actual wheel meshes")
	var shapes:int=0
	for child:Node in drive.body.get_children():
		if child is CollisionShape3D and child.shape!=null:
			shapes+=1
	_check(shapes==5,"one hull and four bounded tyre colliders")
	if drive.config.vehicle_id!=&"dyna":
		_check(2*(float(visual.get("track_center"))+float(visual.get("wheel_half_width")))>float(visual.get("body_width_m")),"tyres wider than body")
		var sprung:Node3D=visual.get_node("Suspension")
		var count:int=0
		var triangles:int=0
		var lod_surfaces:int=0
		for candidate:Node in sprung.find_children("*","MeshInstance3D",true,false):
			var mesh:MeshInstance3D=candidate
			if mesh.mesh!=null:
				count+=1
				for s:int in range(mesh.mesh.get_surface_count()):
					var arrays:Array=mesh.mesh.surface_get_arrays(s)
					if mesh.mesh is ArrayMesh and not mesh.mesh.get("_surfaces")[s].get("lods", []).is_empty():
						lod_surfaces+=1
					if arrays[Mesh.ARRAY_INDEX]!=null:
						triangles+=arrays[Mesh.ARRAY_INDEX].size()/3
					elif arrays[Mesh.ARRAY_VERTEX]!=null:
						triangles+=arrays[Mesh.ARRAY_VERTEX].size()/3
		if drive.config.vehicle_id==&"corsa_cicar":
			_check(count==36 and triangles>100 and triangles<=42000,"imported Thrixel art retains 36 body pieces within its source budget")
			_check(lod_surfaces>0,"Thrixel imported LOD surfaces")
			for part:String in ["plate_front", "plate_rear", "door_FL", "door_FR"]:
				var textured:MeshInstance3D=sprung.find_child(part,true,false)
				var found:bool=false
				for surface:int in range(textured.mesh.get_surface_count()):
					var material:=textured.get_active_material(surface) as StandardMaterial3D
					if material!=null and material.albedo_texture!=null:
						var expected:=Vector2(1024,288) if part.begins_with("plate") else Vector2(1536,1280)
						found=material.albedo_texture.get_size()==expected and material.albedo_texture.get_image().has_mipmaps() and material.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				_check(found,"original embedded texture "+part)
			var names:Array[String]=["wheel_FL","wheel_FR","wheel_RL","wheel_RR"]
			for index:int in range(4):
				var imported:Node3D=hubs[index].get_node("Wheel").find_child(names[index],true,false)
				_check(imported!=null and imported.position.length()<0.001,"Thrixel original named wheel centered on its hub")
			_check(is_equal_approx(drive.config.physical.wheelbase_m, float(visual.get("rear_z"))-float(visual.get("front_z"))),"physical wheelbase matches imported art")
		else:
			_check(count>=2 and triangles>100 and triangles<=25000,"procedural body meshes are detailed and bounded")
		print("FLEET ART ",drive.config.vehicle_id," ",count," meshes, ",triangles," body triangles")

func _individual(id:StringName)->void:
	truck=FleetCatalog.scene_for(id).instantiate()
	root.add_child(truck)
	body=truck.body as CharacterBody3D
	var cfg:VehicleConfig=truck.config
	var p:VehiclePhysicalProfile=cfg.physical
	_check(cfg.vehicle_id==id and truck.is_configured(),"separate resource "+str(id))
	_geometry(truck)
	match id:
		&"dyna":
			_check(cfg.empty_mass_kg==1270 and cfg.load_capacity_units==6 and cfg.max_forward_kmh==61 and cfg.load_can_spill and cfg.uses_dyna_audio,"approved Dyna unchanged")
		&"bus_tilp":
			_check(cfg.empty_mass_kg==12367 and cfg.load_capacity_units==51 and truck.cargo_capacity_kg()==3825 and p.forward_ratios.size()==6 and p.rear_drive_fraction==1,"Intouro mass seats six gears RWD")
			_check(p.nominal_pressure_bar==8.5 and p.road.tow_braked_kg==0 and p.road.approach_degrees==7.65 and p.road.maximum_grade_loaded==0.16,"bus pressure no trailer slope")
			_check(p.road.geometry_angles_are_transition_limits and VehicleRoadState.new().slope_allowed(p.road,0.15,false,1),"smooth hill independent of approach angle")
			await _reset(51)
			_check(truck.mass_kg()==16192 and not truck.try_load_count(52),"real load capacity and weight")
			var cg:Vector3=truck.centre_of_mass_m
			var front:float=VehicleDynamics.front_load_fraction(p,cg,0)*truck.mass_kg()
			_check(front<=cfg.max_front_axle_kg and truck.mass_kg()-front<=cfg.max_rear_axle_kg,"full seats stay below legal axle loads")
			_check(truck.set_doors(true),"stationary door opening")
			await _ticks(60,1,0)
			_check(truck.speed_kmh()<0.3 and truck.doors_open,"bus cannot accelerate with doors open")
			_check(truck.set_doors(false),"closing door permits travel")
			truck.cargo.advance(1,cfg,12,15)
			_check(truck.cargo.count()==51,"people never ejected")
		&"lancia_037":
			_check(cfg.empty_mass_kg==960 and cfg.load_capacity_units==2 and cfg.max_forward_kmh==180 and p.maximum_rpm==8000 and p.rear_drive_fraction==1 and p.manual_sequential and not p.arcade_abs,"rally mass gearing RWD and no ABS")
			_check(is_equal_approx(p.torque_nm(5200),294) and p.oversteer_gain>0 and p.differential_lock>0,"rally torques and LSD")
			await _reset(2)
			_check(truck.shift_gear(1) and truck.powertrain.gear==2 and truck.shift_gear(-1) and truck.powertrain.gear==1,"sequential shifts act on shared powertrain")
		&"corsa_cicar":
			_check(cfg.empty_mass_kg==1090 and cfg.load_capacity_units==5 and p.maximum_rpm==6500 and p.rear_drive_fraction==0 and p.arcade_abs and p.stability_assist>0,"Corsa FWD seats and ABS ESP")
			_check(is_equal_approx(p.torque_nm(1750),205) and p.accessory_power_factor<1 and p.hill_hold_s>0 and cfg.door_count==5,"Corsa turbo air conditioning and hill aid")
	var empty:Vector2=await _brake(0)
	var loaded:Vector2=await _brake(cfg.load_capacity_units)
	_check(empty.x>loaded.x+0.15 and loaded.y>empty.y+0.1,"load reduces acceleration and increases braking distance")
	await _reset(cfg.load_capacity_units)
	await _reach(40)
	await _ticks(24,40.0/cfg.max_forward_kmh,0,.25)
	_check(absf(body.rotation.y)>0.015 and body.is_on_floor() and truck.cargo.count()==cfg.load_capacity_units,"real moderate curve loaded")
	if id==&"corsa_cicar":
		var hubs:Array=body.get_node("Visual").get("_hubs")
		_check(absf(hubs[0].rotation.y)>0.01 and is_zero_approx(hubs[2].rotation.y),"front steering and independent rear wheel")
		_check(absf(hubs[0].get_node("Wheel").rotation.x)>0.01,"actual wheel roll during driving")
	print("FLEET ",id," empty and loaded at 2s km/h ",empty.x,"/",loaded.x," brake from 40 km/h m ",empty.y,"/",loaded.y," yaw ",body.rotation.y)
	truck.queue_free()
	await process_frame

func _session(id:StringName)->void:
	var loader:Node=root.get_node("SceneLoader")
	loader.set("_selected_map",TEST_TRACK)
	var session:Node3D=(load(SESSION_PATH) as PackedScene).instantiate()
	session.set("vehicle_scene",FleetCatalog.scene_for(id))
	root.add_child(session)
	await process_frame
	var actor:VehicleDrive=session.get("vehicle")
	_check(actor!=null and actor.config.vehicle_id==id,"shared session constructs expected vehicle")
	_check(session.get_node("ChaseRig").get("_target")==actor,"shared camera follows actual vehicle")
	if actor == null:
		session.queue_free()
		return
	var camera:Node=session.get_node("ChaseRig/SpringArm")
	_check(float(camera.get("spring_length"))>0,"shared camera arm")
	if id==&"dyna":
		_check(actor.body.has_node("VehicleAudio"),"original diesel audio unchanged")
	else:
		_check(not actor.body.has_node("VehicleAudio"),"no false diesel recordings applied")
		var units:int=actor.config.load_capacity_units
		_check(actor.try_load_count(units),"shared session accepts configured payload")
		var hud:Node=session.get_node("CanvasLayer/HUD")
		await process_frame
		var weight:Label=hud.get_node("%WeightValue")
		_check(weight.text.begins_with(str(roundi(actor.cargo_capacity_kg()))),"existing HUD receives loaded weight without UI redesign")
	session.queue_free()
	root.get_node("GameState").end_session()
	await process_frame

func _run()->void:
	Engine.max_fps=0
	_floor()
	for id:StringName in IDS:
		await _individual(id)
	for id:StringName in IDS:
		await _session(id)
	print("Fleet ", checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
