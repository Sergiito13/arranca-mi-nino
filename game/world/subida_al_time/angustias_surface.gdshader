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
	ALBEDO=mix(base,vec3(0.96,0.95,0.91),mark);
	ROUGHNESS=0.94;
}
