shader_type spatial;
render_mode diffuse_burley;
varying vec3 sea_position;
void vertex(){sea_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	float long_wave=sin(sea_position.x*0.060+sea_position.z*0.035+TIME*0.43);
	float cross_wave=cos(sea_position.z*0.127-sea_position.x*0.058+TIME*0.28);
	float ripples=sin(sea_position.x*0.51+sea_position.z*0.28+long_wave*1.8+TIME*0.56);
	float glint=smoothstep(0.965,1.0,ripples)*smoothstep(0.15,0.9,long_wave*cross_wave);
	vec3 deep=COLOR.rgb*vec3(0.55,0.78,1.07);
	ALBEDO=deep*(0.94+0.07*long_wave+0.04*cross_wave)+vec3(0.18,0.28,0.30)*glint;
	EMISSION=vec3(0.012,0.035,0.05)+vec3(0.025,0.04,0.045)*glint;
	ROUGHNESS=0.57;
	SPECULAR=0.35;
}
