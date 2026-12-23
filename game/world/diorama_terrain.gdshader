shader_type spatial;
render_mode diffuse_burley, specular_disabled;
varying vec3 world_position;
varying vec3 world_normal;
float hash31(vec3 p){
	return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);
}
float noise3(vec3 p){
	vec3 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),
			mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),
			mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);
}
vec2 rock_cell(vec2 p){
	vec2 i=floor(p),f=fract(p);
	float first=10.0,second=10.0,id=0.0;
	for(int y=-1;y<=1;y++){
		for(int x=-1;x<=1;x++){
			vec2 off=vec2(float(x),float(y));
			vec2 cell=i+off;
			vec2 r=vec2(hash31(vec3(cell,1.3)),hash31(vec3(cell,7.5)));
			vec2 delta=off+0.20+r*0.60-f;
			float distance=dot(delta,delta);
			if(distance<first){second=first;first=distance;id=hash31(vec3(cell,2.1));}
			else{second=min(second,distance);}
		}
	}
	return vec2(id,sqrt(second)-sqrt(first));
}
void vertex(){
	world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	float slope=1.0-abs(normalize(world_normal).y);
	float rocky=smoothstep(0.11,0.42,slope);
	float coarse=noise3(world_position*0.37);
	float fine=noise3(world_position*1.9);
	float facets=floor(coarse*5.0)/4.0;
	vec3 rock=mix(vec3(0.22,0.19,0.17),vec3(0.43,0.34,0.26),facets);
	if(rocky>0.15){
		vec2 plane=abs(world_normal.x)>abs(world_normal.z)?world_position.zy:world_position.xy;
		vec2 cell=rock_cell(plane*0.72+vec2(coarse*0.21,fine*0.10));
		float edge=smoothstep(0.008,0.10,cell.y);
		float face=floor(cell.x*5.0)/4.0;
		vec3 block=mix(vec3(0.19,0.165,0.16),vec3(0.48,0.37,0.28),face);
		rock=mix(rock,block*mix(0.67,1.06,edge),0.66);
	}
	vec3 ground=COLOR.rgb*(0.86+0.18*coarse+0.07*fine);
	ALBEDO=mix(ground,rock*(0.88+0.20*fine),rocky*0.78);
	vec3 facet=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(facet,NORMAL)<0.0){facet=-facet;}
	NORMAL=normalize(mix(NORMAL,facet,0.12+rocky*0.76));
	ROUGHNESS=0.98;
}
