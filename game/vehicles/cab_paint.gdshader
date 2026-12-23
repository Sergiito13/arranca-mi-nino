shader_type spatial;
varying vec3 cab_position;
float hash31(vec3 p){ return fract(sin(dot(p,vec3(127.1,311.7,47.3)))*43758.5453); }
float noise3(vec3 p){
	vec3 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){cab_position=VERTEX;}
void fragment(){
	float grime=(1.0-smoothstep(0.52,1.37,cab_position.y))*(0.30+0.70*noise3(cab_position*9.0));
	float scuffs=smoothstep(0.78,0.98,noise3(cab_position*30.0))*grime;
	float dust=clamp(grime*0.48+scuffs*0.22,0.0,0.60);
	vec3 paint=COLOR.rgb*0.85;
	ALBEDO=mix(paint,vec3(0.38,0.30,0.21),dust);
	ROUGHNESS=mix(0.70,0.96,grime);
	SPECULAR=0.25;
}
