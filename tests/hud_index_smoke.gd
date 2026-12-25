extends SceneTree
## The spatial index must retain each segment the old full loop would draw.
func _initialize()->void: call_deferred("_run")
func _run()->void:
	if change_scene_to_file("res://game/driving_session.tscn") != OK: quit(1);return
	await process_frame
	await process_frame
	var map:MapRoot=current_scene.get("active_map")
	var minimap:HudMinimap=current_scene.get_node("CanvasLayer/HUD/%Minimap")
	var dial:HudDial=current_scene.get_node("CanvasLayer/HUD/%Dial")
	var segments: Array = minimap.get("_segments")
	if segments.size() < 500 or dial.get_node_or_null("StaticDialFace") == null:
		push_error("Missing index or cached dial");quit(1);return
	var tests:int=0
	var max_candidates:int=0
	for node:Node in map.get_node("TrafficRoutes").get_children():
		var route:Path3D=node
		for fraction:float in [0.0,0.2,0.4,0.6,0.8,1.0]:
			var p:=route.to_global(route.curve.sample_baked(route.curve.get_baked_length()*fraction))
			var center:=Vector2(p.x,p.z)
			var candidate:Array=minimap.nearby_segments(center)
			max_candidates=maxi(max_candidates,candidate.size())
			for i:int in range(segments.size()):
				var seg:Vector4=segments[i]
				var a:=Vector2(seg.x,seg.y)-center
				var b:=Vector2(seg.z,seg.w)-center
				if not HudGeometry.clip_segment(a,b,HudMinimap.VIEW_RADIUS_M).is_empty() and not i in candidate:
					push_error("Spatial index missed visible route segment");quit(1);return
			tests+=1
	if max_candidates>=segments.size():
		push_error("Index did not reduce candidate count");quit(1);return
	print("HUD index: ",tests," positions, ",segments.size()," total segments; at most ",max_candidates," candidates, no missed segments.")
	quit()
