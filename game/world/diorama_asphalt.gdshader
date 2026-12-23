shader_type spatial;
render_mode diffuse_burley,specular_disabled;
varying vec3 surface_position;
float hash21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){surface_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	float gravel=hash21(floor(surface_position.xz*53.0));
	float patch=hash21(floor(surface_position.xz*1.10));
	// Very subtle aggregate and weathered grey variation; vertex colours
	// still distinguish paved carriageway and earthen shoulders.
	ALBEDO=COLOR.rgb*(0.82+0.10*gravel+0.09*patch);
	ROUGHNESS=0.97;
}
