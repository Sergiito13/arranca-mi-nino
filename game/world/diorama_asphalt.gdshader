shader_type spatial;
render_mode diffuse_burley, specular_disabled;

varying float elevation;
varying float upward;

float hash21(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

void vertex() {
	elevation = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	upward = abs((MODEL_NORMAL_MATRIX * NORMAL).y);
}

void fragment() {
	// LP1 uses longitudinal metres and signed distance from the centreline.
	// Rubber wear follows both lanes through the bends, including hairpins.
	float lateral = abs(UV.y);
	float tracks = abs(abs(lateral - 2.05) - 0.71);
	float wear = 1.0 - smoothstep(0.03, 0.45, tracks);
	float verge = smoothstep(3.26, 4.12, lateral);
	float shoulder = smoothstep(4.09, 4.13, lateral);
	vec2 grain = UV * vec2(20.0, 42.0);
	vec2 footprint = fwidth(grain);
	float resolved = 1.0 - smoothstep(0.34, 1.18, max(footprint.x, footprint.y));
	float gravel = (hash21(floor(grain)) - 0.5) * resolved;
	vec3 surface = COLOR.rgb * (1.0 + 0.039 * gravel - 0.021 * wear);
	surface *= mix(vec3(1.0), vec3(1.045, 1.015, 0.973), verge);

	// The steepest shoulder faces form retaining walls. Stagger the joints
	// by course and map height in world space to avoid stretched aggregate.
	float retaining = shoulder * (1.0 - smoothstep(0.54, 0.79, upward));
	vec2 stone = vec2(UV.x * 1.27, elevation * 2.35);
	vec2 pixel = fwidth(stone);
	if (retaining > 0.0) {
		// Break up the square grid of blocks on cuts under the shoulder.
		stone.y += 0.14 * sin(1.72 * stone.x + 0.6 * stone.y) + 0.08 * sin(4.41 * stone.x);
		float offset = hash21(vec2(floor(stone.y), 4.75));
		stone.x = stone.x * (0.67 + offset * 0.42) + offset + 0.123 * sin(stone.y * 3.24);
		float tone = hash21(floor(stone));
		vec2 local = abs(fract(stone) - 0.5);
		float edge = max(max(local.x, local.y), 0.57 * (local.x + local.y));
		float blur = min(0.24, max(pixel.x, pixel.y));
		float joint = smoothstep(0.432 - blur, 0.493 + blur, edge);
		vec3 rock = mix(vec3(0.195, 0.147, 0.165), vec3(0.427, 0.313, 0.284), tone);
		rock *= 1.0 - joint * 0.26;
		rock = mix(rock, vec3(0.28, 0.24, 0.235), smoothstep(0.1, 0.67, max(pixel.x, pixel.y)));
		surface = mix(surface, rock, retaining);
	}
	ALBEDO = surface;
	ROUGHNESS = 0.97;
}
