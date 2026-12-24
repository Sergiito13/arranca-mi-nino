shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform float opacity : hint_range(0.0, 1.0) = 0.62;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float d = length(p);
	float falloff = 1.0 - smoothstep(0.25, 1.0, d);
	ALBEDO = vec3(0.027, 0.023, 0.019);
	ALPHA = opacity * falloff;
}
