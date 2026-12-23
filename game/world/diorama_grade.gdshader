shader_type canvas_item;
render_mode unshaded;

// This rectangle sits behind the HUD. Compose a thin amber veil over the
// upper sky and a dark blue vignette without a copy of the framebuffer.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float corners = 0.13 * smoothstep(0.33, 2.0, dot(p, p));
	float warmth = 0.028 * (1.0 - smoothstep(0.0, 0.62, UV.y));
	float opacity = corners + warmth * (1.0 - corners);
	vec3 tint = mix(vec3(1.0, 0.67, 0.31), vec3(0.02, 0.05, 0.13),
		corners / max(0.0001, opacity));
	COLOR = vec4(tint, opacity);
}
