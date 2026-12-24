shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A soft sky reflection that changes with view angle. The cabin, dashboard
// and opposite window remain visible through the tint.
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float fresnel = pow(1.0 - abs(dot(VIEW, NORMAL)), 3.0);
	float height = smoothstep(1.11, 1.98, local_position.y);
	float horizon = smoothstep(-0.15, 0.68, reflected.y);
	float sky = clamp(0.22 * horizon + 0.43 * height + 0.33 * fresnel, 0.0, 1.0);
	vec3 tint = mix(vec3(0.115, 0.188, 0.241), vec3(0.345, 0.470, 0.565), sky);
	float sheen = smoothstep(0.68, 1.0, dot(reflected, normalize(vec3(0.66, 0.4, -0.63))));
	ALBEDO = tint + vec3(0.086, 0.095, 0.1) * sheen;
	ALPHA = FRONT_FACING ? (0.88 + 0.06 * fresnel + 0.04 * height) : 0.66;
}
