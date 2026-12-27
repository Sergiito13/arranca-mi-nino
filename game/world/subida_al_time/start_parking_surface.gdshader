shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;
varying vec2 world_plan;
void vertex(){world_plan=VERTEX.xz;}
void fragment(){
	// Only the two surfaces of the initial parking area use this material.
	float paving=smoothstep(0.35,0.46,COLOR.r);
	vec2 grain=world_plan*29.0;
	float detail=1.0-smoothstep(0.5,1.4,length(fwidth(grain)));
	float noise=fract(sin(dot(floor(grain),vec2(12.9898,78.233)))*43758.5453)-0.5;
	vec3 asphalt=vec3(0.18,0.205,0.235)*(1.0+noise*detail*0.07);
	vec2 cell=abs(fract(world_plan/0.55)-0.5);
	float seam=smoothstep(0.475,0.493,max(cell.x,cell.y));
	float seam_detail=1.0-smoothstep(0.25,0.8,length(fwidth(world_plan/0.55)));
	vec3 pavers=vec3(0.36,0.38,0.39)*(1.0-0.12*seam*seam_detail+noise*detail*0.06);
	ALBEDO=mix(asphalt,pavers,paving);
	ROUGHNESS=0.94;
}
