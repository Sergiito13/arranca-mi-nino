shader_type spatial;

// All wear stays attached to the sheet metal, including during body roll.
varying vec3 cab_position;

float fleck(vec3 p) {
	vec3 cell = fract(p * vec3(0.113, 0.097, 0.127));
	cell += dot(cell, cell.yzx + vec3(19.73));
	return fract((cell.x + cell.y) * cell.z);
}

float mottling(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	float near_row = mix(mix(fleck(i), fleck(i+vec3(1,0,0)), f.x),
			mix(fleck(i+vec3(0,1,0)), fleck(i+vec3(1,1,0)), f.x), f.y);
	float far_row = mix(mix(fleck(i+vec3(0,0,1)), fleck(i+vec3(1,0,1)), f.x),
			mix(fleck(i+vec3(0,1,1)), fleck(i+vec3(1,1,1)), f.x), f.y);
	return mix(near_row, far_row, f.z);
}

void vertex() {
	cab_position = VERTEX;
}

void fragment() {
	vec3 p = cab_position;
	float patches = mottling(p * vec3(8.0, 12.0, 8.0));
	float grit = mottling(p * vec3(31.0, 40.0, 31.0));
	float arch = 1.0 - smoothstep(0.43, 0.64, length(p.yz - vec2(0.425, -0.95)));
	float bumper = 1.0 - smoothstep(0.64, 0.72, p.y);
	float lower = 1.0 - smoothstep(0.58, 1.33, p.y);
	float edge = max(arch, bumper * smoothstep(0.28, 0.72, abs(p.x)));
	float dust = lower * (0.12 + 0.34 * patches) + edge * 0.20;

	// Broad, few-colour chips with a narrow ochre edge and exposed steel.
	float wear = patches * 0.58 + grit * 0.42 + edge * 0.10 + lower * 0.05;
	float zone = max(1.0 - smoothstep(1.02, 1.23, p.y), smoothstep(2.05, 2.20, p.y) * 0.48);
	float aa = max(0.012, fwidth(wear) * 0.53);
	float chip = zone * smoothstep(0.75-aa, 0.75+aa, wear);
	float core = zone * smoothstep(0.81-aa, 0.81+aa, wear);
	vec3 paint = mix(COLOR.rgb * 0.75, vec3(0.47, 0.37, 0.27), dust);
	paint = mix(paint, vec3(0.38, 0.24, 0.16), chip * 0.35);
	ALBEDO = mix(paint, vec3(0.28, 0.22, 0.18), core * 0.38);
	ROUGHNESS = 0.73 + 0.22 * dust;
	SPECULAR = 0.22;
}
