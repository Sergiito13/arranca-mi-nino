shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_back;
uniform sampler2D marking_mask : filter_linear_mipmap, repeat_disable;
varying vec2 world_plan;
void vertex(){world_plan=VERTEX.xz;}
void fragment(){
	vec2 uv=(world_plan-vec2(180.0,-5.0))/vec2(250.0,155.0);
	vec2 texels=uv*vec2(textureSize(marking_mask,0));
	float footprint=max(length(dFdx(texels)),length(dFdy(texels)));
	float raw=texture(marking_mask,uv).r;
	float mark=mix(smoothstep(0.35,0.65,raw),raw,smoothstep(0.45,1.8,footprint));
	if(COLOR.r>0.53){mark=raw;}
	vec3 base=COLOR.rgb;
	// Local initial junction only: neutral dark asphalt instead of large purple facets.
	float start_zone=smoothstep(350.0,365.0,world_plan.x)*(1.0-smoothstep(63.0,72.0,world_plan.y));
	float road_only=1.0-smoothstep(0.42,0.52,COLOR.r);
	vec3 asphalt=vec3(0.18,0.205,0.235);
	vec2 grain=world_plan*29.0;
	float detail=1.0-smoothstep(0.5,1.4,length(fwidth(grain)));
	float noise=fract(sin(dot(floor(grain),vec2(12.9898,78.233)))*43758.5453)-0.5;
	asphalt*=1.0+noise*detail*0.12;
	base=mix(base,asphalt,start_zone*road_only);
	vec3 paint=mix(vec3(0.96,0.95,0.91),vec3(0.76,0.76,0.73),start_zone*road_only);
	ALBEDO=mix(base,paint,mark);
	ROUGHNESS=0.94;
}
