extends SceneTree
## Physics checks for both connected lots, the OSM continuation and turn
## paths. The original LP-1 retains its separate all-route coverage test.
const PATHS := {
	"concrete": [Vector2(-476.78,-146.2),Vector2(-477.8,-142.0),Vector2(-475.7,-137.6),Vector2(-473.8,-131.8),Vector2(-477.0,-129.5),Vector2(-478.8,-134),Vector2(-478.2,-139),Vector2(-476.78,-146.2)],
	"north_road": [Vector2(-479.3,-193.5),Vector2(-479.507,-196.304),Vector2(-479.712,-199.903),Vector2(-480.967,-207.755),Vector2(-483.794,-216.511),Vector2(-488.907,-229.383),Vector2(-500.593,-256.606),Vector2(-516.982,-295.071)],
	"gravel": [Vector2(-480.967,-207.755),Vector2(-474.926,-209.88),Vector2(-474.435,-212.741),Vector2(-505.988,-291.35),Vector2(-509.502,-295.253),Vector2(-516.982,-295.071)]
}
func _initialize()->void: call_deferred("_run")
func _run()->void:
	var map:=load("res://game/world/subida_al_time/subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	await physics_frame
	var space:=map.get_world_3d().direct_space_state
	var fail:=0
	var tested:=0
	var highest_grade:=0.0
	var box:=BoxShape3D.new();box.size=Vector3(1.95,1.9,3.2)
	for key:String in PATHS:
		var points:Array=PATHS[key]
		var prior:=Vector3.ZERO
		for i:int in range(points.size()-1):
			var a:Vector2=points[i];var b:Vector2=points[i+1]
			var steps:=maxi(1,ceili(a.distance_to(b)/0.5))
			var direction:=(b-a).normalized()
			var side:=Vector2(-direction.y,direction.x)
			for j:int in range(steps+1):
				var p:=a.lerp(b,float(j)/steps)
				var centre:=Vector3.ZERO
				for offset:float in [-0.75,0.0,0.75]:
					var q:=p+offset*side
					var top:=Vector3(q.x,270,q.y);var bottom:=Vector3(q.x,240,q.y)
					var road:=space.intersect_ray(PhysicsRayQueryParameters3D.create(top,bottom,WorldLayers.ROAD))
					var terrain:=space.intersect_ray(PhysicsRayQueryParameters3D.create(top,bottom,WorldLayers.TERRAIN))
					tested+=1
					if road.is_empty() or (not terrain.is_empty() and terrain.position.y>road.position.y+0.07):
						fail+=1
						if fail<12: print(key," surface or terrain at ",q," road=",road.get("position")," terrain=",terrain.get("position"))
						continue
					if offset==0.0: centre=road.position
				if centre==Vector3.ZERO: continue
				if prior!=Vector3.ZERO and j>0:
					var g:=absf(centre.y-prior.y)/maxf(0.001,Vector2(centre.x-prior.x,centre.z-prior.z).length())
					highest_grade=maxf(highest_grade,g)
					if g>0.22:
						fail+=1
						if fail<12: print(key," grade ",g," at ",centre)
				prior=centre
				var query:=PhysicsShapeQueryParameters3D.new()
				query.shape=box
				query.transform=Transform3D(Basis.looking_at(Vector3(direction.x,0,direction.y),Vector3.UP),centre+Vector3.UP*1.12)
				query.collision_mask=WorldLayers.PROPS|WorldLayers.BUILDINGS
				if not space.intersect_shape(query,1).is_empty():
					fail+=1
					if fail<12: print(key," obstacle at ",centre," ",space.intersect_shape(query,1)[0].collider.name)
	print("MIRADOR access: ",tested," support rays; max grade=",highest_grade,"; failures=",fail)
	quit(0 if fail==0 else 1)
