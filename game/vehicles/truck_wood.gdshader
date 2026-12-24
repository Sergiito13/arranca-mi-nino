shader_type spatial;

// Grain is cut in local metres. The builder stores the long axis in vertex
// alpha so both the upright battens and the planks can share one draw call.
varying vec2 timber_uv;

float random_value(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.113, 0.097, 0.127));
	p += dot(p, p.yzx + vec3(19.73));
	return fract((p.x + p.y) * p.z);
}

float variation(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(uv));
	float a = mix(random_value(cell), random_value(cell + vec2(1, 0)), blend.x);
	float b = mix(random_value(cell + vec2(0, 1)), random_value(cell + vec2(1)), blend.x);
	return mix(a, b, blend.y);
}

void vertex() {
	if (COLOR.a < 0.25) {
		timber_uv = vec2(VERTEX.x, VERTEX.y + VERTEX.z * 0.27);
	} else if (COLOR.a < 0.75) {
		timber_uv = vec2(VERTEX.y, VERTEX.x + VERTEX.z * 0.83);
	} else {
		timber_uv = vec2(VERTEX.z, VERTEX.y + VERTEX.x * 0.47);
	}
}

void fragment() {
	vec2 p = timber_uv;
	// Occasional elliptical knots pull the neighbouring fibres around them.
	vec2 cell = p * vec2(1.3, 4.1);
	vec2 knot = fract(cell) - vec2(0.5);
	vec2 tile = floor(cell);
	knot -= (vec2(random_value(tile), random_value(tile + vec2(12))) - 0.5) * 0.54;
	float d = length(knot * vec2(1.4, 1.0));
	float knot_weight = smoothstep(0.38, 0.88, random_value(tile + vec2(4)));
	float bend = knot_weight * (1.0 - smoothstep(0.0, 0.22, d));
	float swirl = variation(p * vec2(2.4, 11.0));
	p.y += 0.023 * swirl + 0.008 * variation(p * vec2(4.0, 30.0)) + bend * knot.y * 0.22;
	float bands = variation(p * vec2(4.8, 77.0));
	float pores = variation(p * vec2(13.0, 292.0));
	float aa = 1.0 - smoothstep(0.002, 0.012, fwidth(p.y));
	float grain = 0.84 + 0.14 * swirl + 0.18 * bands + aa * (pores - 0.5) * 0.38;
	grain -= 0.28 * knot_weight * (1.0 - smoothstep(0.025, 0.067, d));
	ALBEDO = COLOR.rgb * grain;
	EMISSION = COLOR.rgb * grain * 0.085;
	ROUGHNESS = 0.77 + 0.14 * bands + 0.07 * (pores - 0.5) * aa;
	SPECULAR = 0.20;
}
